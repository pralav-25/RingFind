import SwiftUI
import UIKit

enum Ink {
    static let background = Color(red: 0.048, green: 0.061, blue: 0.070)
    static let panel = Color(red: 0.102, green: 0.119, blue: 0.133)
    static let mint = Color(red: 0.47, green: 1.0, blue: 0.82)
}

struct PillStyle: ButtonStyle {
    var primary = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline)
            .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 52)
            .background(primary ? Ink.mint : Ink.panel, in: Capsule())
            .foregroundStyle(primary ? Ink.background : Color.white)
            .opacity(configuration.isPressed ? 0.70 : 1)
            .contentShape(Capsule())
    }
}

/// The app and action extension use the same gestures and crop logic. A system
/// screenshot stays aligned with the screen when the floating controls move.
struct SearchWorkspace: View {
    let image: UIImage
    let onCancel: () -> Void

    @State private var selection: CGRect?
    @State private var keepEditor = false
    @State private var topDock = false
    @State private var upload: LensUpload?
    @State private var invalid = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            SelectionView(image: image, selection: $selection, onStrokeEnd: submit)
                .ignoresSafeArea()
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Ink.mint, .clear, .clear, Ink.mint],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            VStack(spacing: 0) {
                if !topDock { Spacer(minLength: 0) }
                dock
                if topDock { Spacer(minLength: 0) }
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .sensoryFeedback(.selection, trigger: selection != nil)
        .sheet(item: $upload, onDismiss: {
            if !keepEditor { onCancel() }
            keepEditor = false
        }) { item in
            LensResults(upload: item, changeCrop: {
                keepEditor = true
                selection = nil
                upload = nil
            }, close: { upload = nil })
                .presentationDragIndicator(.visible)
                .presentationDetents([.large])
                .preferredColorScheme(.dark)
        }
        .alert("Couldn’t prepare the image", isPresented: $invalid) {
            Button("OK") { selection = nil }
        } message: {
            Text("Try a smaller area or a different image. Nothing was sent.")
        }
        .privacySensitive()
    }

    private var dock: some View {
        VStack(spacing: 3) {
            Text("Circle an item to send only the framed area to Google Lens when you lift your finger.")
                .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center).padding(.horizontal, 6)
            HStack(spacing: 3) {
                tool("xmark", "Cancel", action: onCancel)
                if selection == nil {
                    Button(action: sendFullImage) {
                        Text("Send full image to Google Lens")
                            .font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Ink.mint, in: RoundedRectangle(cornerRadius: 20))
                            .foregroundStyle(Ink.background)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Uploads everything visible in this image before you select an area.")
                } else {
                    tool("arrow.uturn.backward", "Clear selection") { selection = nil }
                    Button(action: { if let selection { submit(selection) } }) {
                        Label("Search", systemImage: "magnifyingglass")
                            .lineLimit(1).minimumScaleFactor(0.65)
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                            .background(Ink.mint, in: Capsule()).foregroundStyle(Ink.background)
                    }.buttonStyle(.plain).accessibilityHint("Send the framed area to Google Lens.")
                }
                tool(topDock ? "arrow.down.to.line" : "arrow.up.to.line",
                     topDock ? "Move controls to bottom" : "Move controls to top") {
                    withAnimation(reduceMotion ? nil : .snappy) { topDock.toggle() }
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 10).padding(.bottom, 6)
        .frame(maxWidth: 440)
        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 28))
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28))
        .overlay { RoundedRectangle(cornerRadius: 28).stroke(.white.opacity(0.22), lineWidth: 1) }
        .shadow(color: .black.opacity(0.25), radius: 10)
        .foregroundStyle(.white)
    }

    private func tool(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44).contentShape(Circle())
        }.buttonStyle(.plain).accessibilityLabel(title)
    }

    // This explicit button is the only route to a full-image upload. A failed
    // crop or a stroke encompassing the screen must never fall back to it.
    private func sendFullImage() {
        guard upload == nil, selection == nil else { return }
        guard let full = LensUpload(fullImage: image) else {
            invalid = true
            return
        }
        keepEditor = false
        upload = full
    }

    private func submit(_ selection: CGRect) {
        guard upload == nil else { return }
        guard let crop = croppedSelection(from: image, in: selection),
              let framed = LensUpload(crop: crop) else {
            invalid = true
            return
        }
        keepEditor = false
        upload = framed
    }
}
