import SwiftUI
import UIKit

enum Ink {
    static let background = Color(red: 0.039, green: 0.052, blue: 0.059)
    static let panel = Color(red: 0.091, green: 0.112, blue: 0.122)
    static let mint = Color(red: 0.47, green: 1.0, blue: 0.82)
    static let muted = Color(red: 0.69, green: 0.73, blue: 0.74)
}

struct RingMark: View {
    var body: some View {
        GeometryReader { proxy in
            let d = min(proxy.size.width, proxy.size.height)
            ZStack {
                Ellipse().trim(from: 0.07, to: 0.99)
                    .stroke(LinearGradient(colors: [Ink.mint, Color(red: 0.19, green: 0.83, blue: 0.72)],
                                           startPoint: .top, endPoint: .bottom),
                            style: StrokeStyle(lineWidth: d * 0.104, lineCap: .round))
                    .frame(width: d * 0.95, height: d * 0.71).rotationEffect(.degrees(-40))
                Circle().fill(Ink.mint).frame(width: d * 0.23)
            }.frame(width: d, height: d)
        }
        .accessibilityHidden(true)
    }
}

extension View {
    @ViewBuilder
    func ringGlass<S: InsettableShape>(in shape: S, tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else if let tint {
            self.background(tint, in: shape)
        } else {
            self.background(.regularMaterial, in: shape)
        }
    }

    @ViewBuilder
    func glassControls() -> some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 8) { self }
        } else {
            self
        }
    }
}

struct CircleTool: View {
    let icon: String
    var body: some View {
        Image(systemName: icon).font(.system(size: 17, weight: .medium))
            .foregroundStyle(.primary)
            .frame(width: 44, height: 44)
            .ringGlass(in: Circle())
            .contentShape(Circle())
    }
}

struct PillStyle: ButtonStyle {
    var primary = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(primary ? Color.white : Color.primary)
            .ringGlass(in: Capsule(), tint: primary ? Color(uiColor: .systemBlue) : nil)
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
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
            Ink.background.ignoresSafeArea()
            GeometryReader { proxy in
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped().blur(radius: 44).opacity(0.24)
            }.ignoresSafeArea().accessibilityHidden(true).allowsHitTesting(false)
            SelectionView(image: image, selection: $selection, onStrokeEnd: submit)
                .ignoresSafeArea()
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
        VStack(spacing: 11) {
            Text("Circle an item. Lift to send the framed area to Google Lens.")
                .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            HStack(spacing: 12) {
                tool("xmark", "Cancel", action: onCancel)
                if selection == nil {
                    Button(action: sendFullImage) {
                        Label("Send full image", systemImage: "viewfinder")
                            .font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .ringGlass(in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Send full image to Google Lens")
                    .accessibilityHint("Uploads everything visible in this image before you select an area.")
                } else {
                    tool("arrow.uturn.backward", "Clear selection") { selection = nil }
                    Button(action: { if let selection { submit(selection) } }) {
                        Label("Search", systemImage: "magnifyingglass")
                            .lineLimit(1).minimumScaleFactor(0.65)
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                            .ringGlass(in: Capsule(), tint: .blue)
                    }.buttonStyle(.plain).accessibilityHint("Send the framed area to Google Lens.")
                }
                tool(topDock ? "arrow.down.to.line" : "arrow.up.to.line",
                     topDock ? "Move controls to bottom" : "Move controls to top") {
                    withAnimation(reduceMotion ? nil : .snappy) { topDock.toggle() }
                }
            }
            .glassControls()
        }
        .padding(.horizontal, 9)
        .padding(.top, 14).padding(.bottom, 10)
        .frame(maxWidth: 440)
        .foregroundStyle(.white)
    }

    private func tool(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            CircleTool(icon: symbol)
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
