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

    /// Encode the upright pixels away from the UI thread. Nothing is sent
    /// until the caller installs a browser with the returned request.
    static func prepareFullImage(_ image: UIImage) async -> LensUpload? {
        guard !Task.isCancelled, let bitmap = image.cgImage else { return nil }
        let prepared = await Task.detached(priority: .userInitiated) {
            autoreleasepool { LensUpload(fullImage: UIImage(cgImage: bitmap)) }
        }.value
        return Task.isCancelled ? nil : prepared
    }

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

/// The same surface stays up during capture, JPEG preparation and web navigation.
/// Direct embeds it in the existing extension instead of animating a second sheet.
struct LensResults: View {
    let upload: LensUpload?
    let changeCrop: (() -> Void)?
    let close: () -> Void
    var disableDirect: (() -> Void)? = nil
    var preview: UIImage? = nil
    @State private var attempt = 0
    @State private var loading = true
    @State private var errorMessage: String?
    @State private var site = "lens.google.com"
    @GestureState private var pull: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var direct: Bool { disableDirect != nil }
    private var waiting: Bool { loading && errorMessage == nil }
    private var whole: Bool { upload?.scope == .fullImage || direct }

    var body: some View {
        VStack(spacing: 0) {
            if direct {
                VStack(spacing: 0) {
                    Capsule().fill(.white.opacity(0.32)).frame(width: 38, height: 5).padding(.top, 8)
                    toolbar
                }
                .contentShape(Rectangle()).simultaneousGesture(dismissGesture)
            } else {
                toolbar.padding(.top, 8)
            }
            Divider().opacity(waiting ? 0 : 1)
            ZStack {
                if let errorMessage {
                    ContentUnavailableView {
                        Label("Search unavailable", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button(whole ? "Resend full image to Google" : "Resend crop to Google") {
                            attempt += 1
                            site = "lens.google.com"
                            loading = true
                            self.errorMessage = nil
                        }.buttonStyle(.bordered)
                        if let changeCrop { Button("Change selection", action: changeCrop) }
                    }
                } else {
                    if let upload {
                        LensBrowser(request: upload.request, site: $site, loading: $loading, errorMessage: $errorMessage)
                            .id(attempt)
                            .opacity(loading ? 0 : 1)
                            .accessibilityHidden(loading)
                            .allowsHitTesting(!loading)
                    }
                    if loading {
                        SearchProgress(label: "Opening Google Lens")
                            .transition(.opacity)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: loading)
        }
        .background {
            ZStack {
                Ink.background
                if waiting {
                    if let preview {
                        GeometryReader { proxy in
                            Image(uiImage: preview).resizable().scaledToFill()
                                .frame(width: proxy.size.width, height: proxy.size.height)
                                .clipped().blur(radius: 16).opacity(0.28)
                        }
                        .accessibilityHidden(true)
                        .transition(.opacity)
                    }
                    RadialGradient(colors: [Ink.mint.opacity(0.10), .clear],
                                   center: .center, startRadius: 0, endRadius: 220)
                }
            }
            .ignoresSafeArea()
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: preview != nil)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: waiting)
        }
        .tint(Ink.mint)
        .offset(y: reduceMotion ? 0 : pull)
        .animation(reduceMotion ? nil : .snappy(duration: 0.20), value: pull == 0)
        .accessibilityAction(.escape, close)
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            if let disableDirect {
                Menu {
                    Button("Turn off automatic uploads", systemImage: "hand.raised", action: disableDirect)
                } label: {
                    CircleTool(icon: "gearshape")
                }.accessibilityLabel("RingFind Direct settings")
            } else if let changeCrop {
                Button(action: changeCrop) { CircleTool(icon: "crop") }
                    .accessibilityLabel("Change selection")
            }
            Spacer(minLength: 0)
            VStack(spacing: 2) {
                Text(whole ? "Full image" : "Selection").font(.headline)
                Text(site).font(.caption).foregroundStyle(Ink.muted).lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .opacity(waiting ? 0 : 1).accessibilityHidden(waiting)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: waiting)
            Spacer(minLength: 0)
            Button(action: close) { CircleTool(icon: "xmark") }
                .accessibilityLabel("Close search")
        }
        .glassControls()
        .padding(.vertical, 8).padding(.horizontal, 13)
        .foregroundStyle(.white)
    }

    // Only the handle and header recognize this drag. Lens keeps all its native
    // scrolling, zoom and selection gestures below the header.
    private var dismissGesture: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($pull) { value, state, transaction in
                transaction.animation = nil
                state = max(0, value.translation.height)
            }.onEnded { value in
                let dy = value.translation.height
                if dy > abs(value.translation.width),
                   dy > 75 || (dy > 24 && value.predictedEndTranslation.height > 130) {
                    close()
                }
            }
    }
}

struct SearchProgress: View {
    let label: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spinning = false

    var body: some View {
        VStack(spacing: 22) {
            RingMark().frame(width: 54, height: 54)
                .rotationEffect(.degrees(spinning && !reduceMotion ? 360 : 0))
                .animation(reduceMotion ? nil : .linear(duration: 1.7).repeatForever(autoreverses: false),
                           value: spinning)
            Text(label).font(.headline).multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .onAppear { spinning = true }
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
        browser.underPageBackgroundColor = .black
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
            parent.errorMessage = "Check your connection and try again."
        }
    }
}
