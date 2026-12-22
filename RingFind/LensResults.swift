import Foundation
import SwiftUI
import UIKit
import WebKit

/// Scope is fixed when the request is made, so a retry cannot expand a crop.
struct LensUpload: Identifiable {
    enum Scope {
        case crop, fullImage
    }

    let id = UUID()
    let scope: Scope
    let request: URLRequest

    init?(crop: UIImage) { self.init(image: crop, scope: .crop) }
    init?(fullImage: UIImage) { self.init(image: fullImage, scope: .fullImage) }

    // Re-render on an opaque canvas to strip source metadata and hidden pixels.
    private init?(image: UIImage, scope: Scope) {
        guard let source = image.cgImage, source.width > 0, source.height > 0,
              let url = URL(string: "https://lens.google.com/v3/upload") else { return nil }
        let scale = min(1.0, 1600.0 / CGFloat(max(source.width, source.height)))
        let size = CGSize(width: max(1, (CGFloat(source.width) * scale).rounded()),
                          height: max(1, (CGFloat(source.height) * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = 1
        format.preferredRange = .standard
        let jpeg = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.91) { ctx in
            let bounds = CGRect(origin: .zero, size: size)
            UIColor.white.setFill()
            ctx.fill(bounds)
            UIImage(cgImage: source).draw(in: bounds)
        }
        guard !jpeg.isEmpty else { return nil }
        // Same public multipart field as the Google Lens web upload form.
        // This is a web integration, not a versioned developer API.
        let boundary = "RingFind-" + UUID().uuidString
        var form = Data("--\(boundary)\r\n".utf8)
        let filename = scope == .fullImage ? "image.jpg" : "crop.jpg"
        form.append(Data("Content-Disposition: form-data; name=\"encoded_image\"; filename=\"\(filename)\"\r\n".utf8))
        form.append(Data("Content-Type: image/jpeg\r\n\r\n".utf8))
        form.append(jpeg)
        form.append(Data("\r\n--\(boundary)--\r\n".utf8))
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = form
        self.scope = scope
        self.request = request
    }
}

struct LensResults: View {
    let upload: LensUpload
    let changeCrop: (() -> Void)?
    let close: () -> Void
    var disableDirect: (() -> Void)? = nil
    @State private var attempt = 0
    @State private var loading = true
    @State private var errorMessage: String?
    @State private var site = "lens.google.com"

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if let disableDirect {
                    Menu {
                        Button("Turn off automatic uploads", systemImage: "hand.raised", action: disableDirect)
                    } label: {
                        Image(systemName: "gearshape").frame(width: 44, height: 44)
                    }.accessibilityLabel("RingFind Direct settings")
                } else if let changeCrop {
                    Button(action: changeCrop) {
                        Image(systemName: "crop").frame(width: 44, height: 44)
                    }.accessibilityLabel("Change selection")
                }
                Spacer()
                VStack(spacing: 1) {
                    Text(upload.scope == .fullImage ? "Full image" : "Visual search").font(.headline)
                    Text(site).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel("Close search")
            }
            .padding(.top, 14).padding(.bottom, 8).padding(.horizontal, 8)
            .foregroundStyle(.white)
            Divider()
            ZStack {
                if let errorMessage {
                    ContentUnavailableView {
                        Label("Search unavailable", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button(upload.scope == .fullImage ? "Resend full image to Google" : "Resend crop to Google") {
                            attempt += 1
                            site = "lens.google.com"
                            loading = true
                            self.errorMessage = nil
                        }.buttonStyle(.bordered)
                        if let changeCrop { Button("Change selection", action: changeCrop) }
                    }
                } else {
                    LensBrowser(request: upload.request, site: $site, loading: $loading, errorMessage: $errorMessage)
                        .id(attempt)
                    if loading {
                        ProgressView(upload.scope == .fullImage ? "Loading Google Lens…" : "Loading results…").padding(24)
                            .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 18))
                            .allowsHitTesting(false)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Ink.background).tint(Ink.mint)
    }
}

private struct LensBrowser: UIViewRepresentable {
    let request: URLRequest
    @Binding var site: String
    @Binding var loading: Bool
    @Binding var errorMessage: String?

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        let browser = WKWebView(frame: .zero, configuration: config)
        browser.isOpaque = false
        browser.navigationDelegate = context.coordinator
        browser.allowsBackForwardNavigationGestures = true
        browser.load(request)
        return browser
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.navigationDelegate = nil
        uiView.stopLoading()
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        private let parent: LensBrowser
        init(_ parent: LensBrowser) { self.parent = parent }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let request = navigationAction.request
            guard let url = request.url, url.scheme?.lowercased() == "https" else {
                decisionHandler(.cancel)
                return
            }
            // A 307/308 redirect must never forward the upload off Google.
            if request.httpMethod == "POST", let host = url.host?.lowercased(),
               host != "google.com", !host.hasSuffix(".google.com") {
                decisionHandler(.cancel)
                return
            }
            // Keep normal result links inside this sheet, even for new-window links.
            if (navigationAction.targetFrame == nil || navigationAction.navigationType == .linkActivated),
               navigationAction.targetFrame?.isMainFrame != false, request.httpMethod == "GET" {
                decisionHandler(.cancel)
                webView.load(request)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if navigationResponse.isForMainFrame, let http = navigationResponse.response as? HTTPURLResponse {
                if http.statusCode >= 400 || !navigationResponse.canShowMIMEType {
                    decisionHandler(.cancel)
                    parent.errorMessage = http.statusCode == 429
                        ? "Google has temporarily limited searches. Try again later."
                        : "The site couldn’t show this search. Try another selection or try again later."
                    return
                }
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            parent.site = webView.url?.host ?? "Search"
            parent.loading = false
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            parent.loading = false
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            parent.errorMessage = "The results page closed. Try a smaller selection."
        }
        private func handle(_ error: Error) {
            let failure = error as NSError
            guard failure.code != NSURLErrorCancelled,
                  !(failure.domain == "WebKitErrorDomain" && failure.code == 102) else { return }
            parent.errorMessage = "Check your connection and try again. You can also change the selection."
        }
    }
}
