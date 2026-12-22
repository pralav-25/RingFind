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
    let image: UIImage
    let finish: () -> Void
    private let consent = DirectConsent(defaults: .standard)
    @State private var session = DirectSession()
    @State private var upload: LensUpload?
    @State private var failed = false

    var body: some View {
        ZStack {
            Ink.background.ignoresSafeArea()
            if failed {
                ContentUnavailableView {
                    Label("Image unavailable", systemImage: "photo")
                } description: {
                    Text("RingFind couldn’t prepare this image. Nothing was sent.")
                } actions: {
                    Button("Close", action: finish)
                    Button("Turn off automatic uploads") {
                        consent.revoke()
                        finish()
                    }
                }
            } else if session.started || consent.allowed {
                ProgressView("Opening Google Lens…")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Label("RingFind Direct", systemImage: "viewfinder")
                            .foregroundStyle(Ink.mint).font(.headline)
                        Text("Send full images automatically?")
                            .font(.title.bold()).fixedSize(horizontal: false, vertical: true)
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 170)
                            .accessibilityLabel("Image ready to send")
                        Text("Google Lens will receive this entire image and every image you share with RingFind Direct, including screenshots from the Action button.")
                        Text("Messages, notifications and other private details can be visible. Uploads happen before you select an item.")
                        Text("To stop future uploads, open the gear in the results and choose Turn off automatic uploads.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("Allow and send full image") {
                            consent.allow()
                            startIfAllowed()
                        }.buttonStyle(PillStyle())
                        Button("Cancel", action: finish).buttonStyle(PillStyle(primary: false))
                    }
                    .frame(maxWidth: 500)
                    .padding(22)
                }
            }
        }
        .preferredColorScheme(.dark)
        .privacySensitive()
        .onAppear(perform: startIfAllowed)
        .sheet(item: $upload, onDismiss: finish) { item in
            LensResults(upload: item, changeCrop: nil, close: { upload = nil }, disableDirect: {
                consent.revoke()
                upload = nil
            })
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .preferredColorScheme(.dark)
        }
    }

    private func startIfAllowed() {
        guard session.begin(ifAllowedBy: consent) else { return }
        guard let prepared = LensUpload(fullImage: image) else {
            failed = true
            return
        }
        upload = prepared
    }
}
