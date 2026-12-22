import Foundation

/// This preference lives only in the dedicated share extension's container.
/// No other RingFind workflow can enable it or use it to send an image.
struct DirectConsent {
    private static let key = "ringfind.direct.google.fullImage.v1"
    let defaults: UserDefaults

    var allowed: Bool { defaults.bool(forKey: Self.key) }
    func allow() { defaults.set(true, forKey: Self.key) }
    func revoke() { defaults.removeObject(forKey: Self.key) }
}

/// One automatic search at most for each presentation of the extension.
struct DirectSession {
    private(set) var started = false

    mutating func begin(ifAllowedBy consent: DirectConsent) -> Bool {
        guard !started, consent.allowed else { return false }
        started = true
        return true
    }
}

import SwiftUI
import UIKit

struct DirectSearch: View {
    let image: UIImage?
    let finish: () -> Void
    private let consent = DirectConsent(defaults: .standard)
    @State private var approved = DirectConsent(defaults: .standard).allowed
    @State private var session = DirectSession()
    @State private var upload: LensUpload?
    @State private var failed = false
    @State private var closing = false

    var body: some View {
        ZStack {
            Ink.background.ignoresSafeArea()
            if failed {
                ContentUnavailableView {
                    Label("Image unavailable", systemImage: "photo")
                } description: {
                    Text("RingFind couldn’t prepare this image. Nothing was sent.")
                } actions: {
                    Button("Close", action: close)
                    Button("Turn off automatic uploads", action: revoke)
                }
            } else if approved {
                LensResults(upload: upload, changeCrop: nil, close: close, disableDirect: revoke, preview: image)
            } else if let image {
                consentView(image)
            } else {
                SearchProgress(label: "Opening image")
                    .overlay(alignment: .topTrailing) {
                        Button(action: close) { CircleTool(icon: "xmark") }
                            .accessibilityLabel("Cancel").padding()
                    }
            }
        }
        .preferredColorScheme(.dark)
        .privacySensitive()
        .task(id: approved && image != nil) {
            guard !closing, approved, let image, session.begin(ifAllowedBy: consent) else { return }
            let prepared = await LensUpload.prepareFullImage(image)
            guard !Task.isCancelled, !closing, consent.allowed else { return }
            guard let prepared else { failed = true; return }
            upload = prepared
        }
    }

    private func consentView(_ image: UIImage) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxHeight: 210).clipShape(RoundedRectangle(cornerRadius: 14))
                    .accessibilityLabel("Image to share")
                Text("Allow automatic uploads?")
                    .font(.title.bold()).multilineTextAlignment(.center)
                Text("Google Lens will receive this entire image and every future image shared with RingFind Direct, including Action button screenshots.")
                Text("Messages and notifications are included. Uploads start before you select an item.")
                Text("To stop, open the gear in results and turn off automatic uploads.")
                    .font(.footnote).foregroundStyle(Ink.muted)
                Button("Allow and send full image") {
                    guard !closing else { return }
                    consent.allow()
                    approved = true
                }.buttonStyle(PillStyle())
                Button("Cancel", action: close).frame(minHeight: 44)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 460).padding(24)
        }.scrollBounceBehavior(.basedOnSize)
    }

    private func revoke() {
        consent.revoke()
        close()
    }

    private func close() {
        guard !closing else { return }
        closing = true
        finish()
    }
}
