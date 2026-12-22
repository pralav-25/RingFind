import PhotosUI
import SwiftUI
import UIKit

@main
struct RingFindApp: App {
    var body: some Scene {
        WindowGroup {
            #if targetEnvironment(macCatalyst)
            PhoneDemo().tint(Ink.mint).preferredColorScheme(.dark)
            #else
            StartScreen()
            #endif
        }
    }
}

private struct StartScreen: View {
    private struct Source: Identifiable {
        let id = UUID()
        let image: UIImage
    }
    @State private var source: Source?
    @State private var item: PhotosPickerItem?
    @State private var isReading = false
    @State private var showGuide = false
    @State private var failed = false
    @State private var showPrivacy = false

    var body: some View {
        NavigationStack {
            GeometryReader { bounds in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        Spacer(minLength: 14)
                        Button(action: trySample) {
                            SamplePhoto()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Try the sample camera photo")
                        .accessibilityHint("Opens the photo so you can circle an item.")
                        VStack(spacing: 6) {
                            Text("Circle an item").font(.title2.bold())
                            Text("Lift your finger to search the framed area with Google Lens.")
                                .font(.subheadline).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18).padding(.top, 24)
                        Spacer(minLength: 30)
                        VStack(spacing: 14) {
                            PhotosPicker(selection: $item, matching: .images) {
                                Label(isReading ? "Opening…" : "Choose a Photo", systemImage: "photo.on.rectangle")
                            }
                            .buttonStyle(PillStyle())
                            Button { showGuide = true } label: {
                                Label("Set Up Action Button", systemImage: "iphone.gen3")
                            }.buttonStyle(PillStyle(primary: false))
                        }
                        .glassControls().padding(.bottom, 22)
                    }
                    .frame(maxWidth: 460, minHeight: bounds.size.height)
                    .padding(.horizontal, 22)
                    .frame(maxWidth: .infinity)
                    .disabled(isReading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .background {
                    ZStack {
                        Color(uiColor: .systemBackground)
                        RadialGradient(colors: [.orange.opacity(0.17), .clear],
                                       center: UnitPoint(x: 0.85, y: 0.35),
                                       startRadius: 0, endRadius: bounds.size.width)
                    }.ignoresSafeArea()
                }
            }
            .navigationTitle("RingFind")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showPrivacy = true } label: {
                        Image(systemName: "info.circle")
                    }.accessibilityLabel("Privacy and Sharing")
                }
            }
        }
        .sheet(isPresented: $showGuide) { Guide() }
        .sheet(isPresented: $showPrivacy) { SharingGuide() }
        .fullScreenCover(item: $source) { current in
            SearchWorkspace(image: current.image) { source = nil }
        }
        .alert("Couldn’t read this picture", isPresented: $failed) {
            Button("OK") {}
        } message: { Text("Try a different photo or screenshot.") }
        .task(id: item) {
            guard let item else { return }
            isReading = true
            defer { isReading = false; self.item = nil }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw ImageLoader.Failure.invalidImage
                }
                let image = try await ImageLoader.load(data)
                source = Source(image: image)
            } catch is CancellationError {
                return
            } catch { failed = true }
        }
    }

    private func trySample() {
        guard let image = UIImage(named: "Camera") else { failed = true; return }
        source = Source(image: image)
    }
}

/// The arc is drawn in the camera photo's coordinate space so it stays on the
/// lens on compact screens, in landscape and at different display scales.
private struct SamplePhoto: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var traced = false

    var body: some View {
        Color.clear.aspectRatio(1.15, contentMode: .fit)
            .overlay {
                Image("Camera").resizable().scaledToFill()
                    .aspectRatio(1.15, contentMode: .fit).clipped()
            }
            .overlay {
                GeometryReader { proxy in
                    let h = proxy.size.height
                    let d = h * 1200 / 850
                    Path { trace in
                        trace.move(to: CGPoint(x: d * 0.636, y: h * 0.30))
                        trace.addCurve(to: CGPoint(x: d * 0.318, y: h * 0.535),
                                       control1: CGPoint(x: d * 0.533, y: h * 0.145),
                                       control2: CGPoint(x: d * 0.322, y: h * 0.282))
                        trace.addCurve(to: CGPoint(x: d * 0.692, y: h * 0.57),
                                       control1: CGPoint(x: d * 0.307, y: h * 0.904),
                                       control2: CGPoint(x: d * 0.645, y: h * 0.839))
                        trace.addCurve(to: CGPoint(x: d * 0.53, y: h * 0.248),
                                       control1: CGPoint(x: d * 0.739, y: h * 0.311),
                                       control2: CGPoint(x: d * 0.618, y: h * 0.207))
                    }
                    .trim(from: 0, to: traced || reduceMotion ? 1 : 0)
                    .stroke(Ink.mint, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .offset(x: (proxy.size.width - d) / 2)
                    .shadow(color: .black.opacity(0.48), radius: 2, y: 1)
                    .onAppear {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.72)) { traced = true }
                    }
                }
            }
            .overlay(alignment: .bottomLeading) {
                Label("Try Sample", systemImage: "hand.draw")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.primary)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .ringGlass(in: Capsule())
                    .environment(\.colorScheme, .light)
                    .padding(15)
            }
            .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
            .contentShape(Rectangle())
    }
}

#if targetEnvironment(macCatalyst)
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The device frame simulates the Action button and share sheet. Selection and
/// search run through the same workspace that the iPhone action presents.
struct PhoneDemo: View {
    private enum Stage: Int { case idle, share, select }
    @State private var stage: Stage = .idle
    @State private var picture = UIImage(named: "Camera") ?? UIImage()
    @State private var usingSample = true
    @State private var choosing = false
    @State private var loading = false
    @State private var failed = false
    @GestureState private var pressing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { bounds in
            let wide = bounds.size.width >= 685
            let short = bounds.size.height < 720
            let spacing: CGFloat = wide ? min(bounds.size.width * 0.08, 110) : 24
            let available = wide ? bounds.size.width * 0.42 : bounds.size.width - 48
            let width = max(240, min(420, min(available, max(280, (bounds.size.height - 58) / 2.065))))
            let layout = wide ? AnyLayout(HStackLayout(spacing: spacing)) : AnyLayout(VStackLayout(spacing: spacing))
            ScrollView(.vertical) {
                layout {
                    instructions(compact: short || !wide)
                        .frame(maxWidth: wide ? 390 : 420, alignment: .leading)
                    device(width: width, height: width * 2.065)
                }
                .frame(maxWidth: 1000)
                .padding(.vertical, 24)
                .padding(.horizontal, wide ? 36 : 20)
                .frame(maxWidth: .infinity, minHeight: bounds.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background {
                RadialGradient(colors: [Color(red: 0.09, green: 0.18, blue: 0.15), Ink.background],
                               center: UnitPoint(x: wide ? 0.73 : 0.5, y: 0.46),
                               startRadius: 0, endRadius: max(bounds.size.width * 0.47, 440))
                    .ignoresSafeArea()
            }
        }
        .preferredColorScheme(.dark)
        .tint(Ink.mint)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.image]) { result in
            switch result {
            case .success(let url): readPhoto(url)
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError { failed = true }
            }
        }
        .alert("Couldn’t open the image", isPresented: $failed) {
            Button("OK") {}
        } message: {
            Text("Try a different photo or screenshot.")
        }
    }

    private func instructions(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 20 : 32) {
            HStack(spacing: 11) {
                Image("AppIconInline").resizable().frame(width: 39, height: 39)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .accessibilityHidden(true)
                Text("RingFind").font(.system(size: 24, weight: .bold)).tracking(-0.8)
                Text("Mac preview").font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.78))
                    .padding(.vertical, 5).padding(.horizontal, 11)
                    .overlay(Capsule().stroke(.white.opacity(0.2)))
            }
            VStack(alignment: .leading, spacing: -5) {
                Text("Hold, then")
                Text("circle it.")
                    .foregroundStyle(Ink.mint)
                    .overlay(alignment: .bottom) {
                        GeometryReader { geo in
                            Path { path in
                                path.move(to: CGPoint(x: 0, y: 10))
                                path.addQuadCurve(to: CGPoint(x: geo.size.width, y: 8),
                                                  control: CGPoint(x: geo.size.width * 0.55, y: -4))
                            }
                            .stroke(Ink.mint, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        }
                        .frame(height: 12).offset(y: 6)
                    }
            }
            .font(.system(size: compact ? 52 : 69, weight: .bold))
            .tracking(-2.8).minimumScaleFactor(0.65).lineLimit(1)
            .padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 13) {
                step(.idle, "Click or hold the Action button.")
                step(.share, "Choose RingFind in the share sheet.")
                step(.select, "Circle an item to search.")
            }
            Label {
                Text("When you release, RingFind sends the rectangular crop around your selection to Google Lens.")
                    .font(.system(size: 15, weight: .medium)).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "arrow.up.right.circle").foregroundStyle(Ink.mint)
            }
            .foregroundStyle(.white.opacity(0.85))
            HStack(spacing: 16) {
                Button { choosing = true } label: {
                    Label(loading ? "Opening…" : "Choose photo", systemImage: "photo")
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, 18).frame(height: 47)
                        .background(.white.opacity(0.06), in: Capsule())
                        .overlay(Capsule().stroke(.white.opacity(0.18)))
                }
                .buttonStyle(.plain).keyboardShortcut("o", modifiers: .command)
                if !usingSample {
                    Button("Use sample") {
                        if let sample = UIImage(named: "Camera") {
                            stage = .idle
                            picture = sample
                            usingSample = true
                        }
                    }
                    .buttonStyle(.plain).foregroundStyle(Ink.mint)
                }
            }.disabled(loading)
        }
    }

    private func step(_ item: Stage, _ text: String) -> some View {
        let active = stage == item
        let complete = stage.rawValue > item.rawValue
        return HStack(spacing: 13) {
            ZStack {
                Circle().fill(active ? Ink.mint : Color.clear)
                if !active { Circle().stroke(complete ? Ink.mint.opacity(0.44) : .white.opacity(0.22)) }
                if complete {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Ink.mint)
                } else {
                    Text("\(item.rawValue + 1)").font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(active ? Ink.background : .white.opacity(0.7))
                }
            }.frame(width: 29, height: 29)
            Text(text).font(.system(size: 17, weight: .medium)).tracking(-0.2)
                .foregroundStyle(.white.opacity(active ? 1 : 0.66))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func device(width: CGFloat, height: CGFloat) -> some View {
        let radius = width * 0.155
        let shell = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let glass = RoundedRectangle(cornerRadius: radius - 10, style: .continuous)
        return ZStack(alignment: .topLeading) {
            ForEach([0.275, 0.365], id: \.self) { position in
                Capsule().fill(Color(white: 0.32)).frame(width: 7, height: height * 0.065)
                    .offset(x: -3, y: height * CGFloat(position))
            }
            shell.fill(LinearGradient(colors: [.gray, Color(white: 0.14), .black, Color(white: 0.43), Ink.panel],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(shell.stroke(.white.opacity(0.22), lineWidth: 1))
                .shadow(color: .black.opacity(0.54), radius: 36, x: 2, y: 25)
            RoundedRectangle(cornerRadius: radius - 6, style: .continuous).fill(.black).padding(6)
            ZStack {
                if stage == .select {
                    SearchWorkspace(image: picture) { stage = .idle }
                        .id(ObjectIdentifier(picture))
                } else {
                    original(width: width - 20, height: height - 20)
                    if stage == .share {
                        Color.black.opacity(0.3).onTapGesture { stage = .idle }
                        shareSheet.transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .frame(width: width - 20, height: height - 20)
            .clipShape(glass)
            .padding(10)
            if stage == .idle {
                actionKey.offset(x: -12, y: height * 0.195 - 32)
            }
        }.frame(width: width, height: height)
    }

    private func original(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            Image(uiImage: picture).resizable().scaledToFill()
                .frame(width: width, height: height).clipped().blur(radius: 34).scaleEffect(1.25)
            LinearGradient(colors: [.black.opacity(0.73), .black.opacity(0.34), .black.opacity(0.87)],
                           startPoint: .top, endPoint: .bottom)
            Image(uiImage: picture).resizable().scaledToFit()
                .frame(width: width, height: height * 0.72)
            VStack {
                HStack(spacing: 5) {
                    Text("9:41").font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Image(systemName: "cellularbars")
                    Image(systemName: "wifi")
                    Image(systemName: "battery.100percent")
                }.font(.system(size: 12)).padding(.horizontal, width * 0.08)
                    .frame(height: height * 0.045)
                    .overlay(Capsule().fill(.black).frame(width: width * 0.31))
                Spacer()
                Text(usingSample ? "Sample photo" : "Your photo")
                    .font(.subheadline.weight(.semibold)).padding(.bottom, height * 0.045)
                Capsule().fill(.white).frame(width: width * 0.37, height: 4)
            }.padding(.vertical, 12)
        }
        .frame(width: width, height: height)
        .privacySensitive()
    }

    private var actionKey: some View {
        Button(action: presentShare) {
            HStack(spacing: 9) {
                Capsule()
                    .fill(LinearGradient(colors: [Ink.mint, Color(red: 0.1, green: 0.52, blue: 0.42)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: 10, height: 43)
                    .overlay(Capsule().stroke(Ink.mint, lineWidth: 1))
                    .shadow(color: Ink.mint.opacity(0.8), radius: pressing ? 16 : 9)
                    .offset(x: pressing ? 3 : 0)
                Path { path in
                    path.move(to: CGPoint(x: 42, y: 22))
                    path.addQuadCurve(to: CGPoint(x: 3, y: 15), control: CGPoint(x: 24, y: 3))
                    path.addLine(to: CGPoint(x: 13, y: 4))
                    path.move(to: CGPoint(x: 3, y: 15))
                    path.addLine(to: CGPoint(x: 17, y: 18))
                }
                .stroke(Ink.mint, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                .frame(width: 43, height: 29).shadow(radius: 3)
                Text("Hold Action button")
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.mint)
                    .padding(.vertical, 10).padding(.horizontal, 14)
                    .background(Color(red: 0.07, green: 0.15, blue: 0.13), in: Capsule())
                    .overlay(Capsule().stroke(Ink.mint.opacity(0.32)))
            }.padding(.leading, 5).frame(height: 64).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.space, modifiers: [])
        .accessibilityLabel("Open the simulated share sheet")
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.45)
            .updating($pressing) { value, state, _ in state = value }
            .onEnded { _ in presentShare() })
    }

    private func presentShare() {
        guard stage == .idle else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.27)) { stage = .share }
    }

    private var shareSheet: some View {
        VStack(spacing: 12) {
            Capsule().fill(.white.opacity(0.32)).frame(width: 40, height: 5)
            HStack(spacing: 12) {
                Image(uiImage: picture).resizable().scaledToFill().frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Screenshot").font(.headline)
                    Text("Choose an action").font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
            }.padding(5)
            Button { stage = .select } label: {
                HStack(spacing: 12) {
                    Image("AppIconInline").resizable().frame(width: 36, height: 36)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    Text("RingFind").font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
                .padding(14).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 17))
                .overlay(RoundedRectangle(cornerRadius: 17).stroke(Ink.mint.opacity(0.4)))
            }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
            Button("Cancel") { stage = .idle }
                .buttonStyle(PillStyle(primary: false)).keyboardShortcut(.cancelAction)
        }
        .padding(.top, 10).padding(.bottom, 23).padding(.horizontal, 15)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private func readPhoto(_ url: URL) {
        loading = true
        Task { @MainActor in
            defer { loading = false }
            do {
                let data = try await Task.detached(priority: .userInitiated) {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    return try Data(contentsOf: url)
                }.value
                let photo = try await ImageLoader.load(data)
                stage = .idle
                picture = photo
                usingSample = false
            } catch { failed = true }
        }
    }
}
#endif
