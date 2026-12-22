import SwiftUI
import UIKit

/// Install one hosting controller before the extension comes onscreen. Keep it
/// alive through loading and results so the screen never flashes between hosts.
@MainActor private final class SharedScreen: ObservableObject {
    struct Problem {
        let reason: ImageLoader.ShareFailure
        let details: String
    }
    @Published var image: UIImage?
    @Published var problem: Problem?
}

private struct ExtensionContent: View {
    @ObservedObject var screen: SharedScreen
    let retry: () -> Void
    let finish: () -> Void

    var body: some View {
        Group {
            if let problem = screen.problem {
                ContentUnavailableView {
                    Label("Image unavailable", systemImage: "photo")
                } description: {
                    Text(message(for: problem.reason) + " Nothing was sent.")
                    Text(problem.details).font(.caption.monospaced()).foregroundStyle(.secondary)
                } actions: {
                    if problem.reason != .multiple { Button("Retry", action: retry) }
                    Button("Close", action: finish)
                }
            } else {
                #if RINGFIND_DIRECT
                DirectSearch(image: screen.image, finish: finish)
                #else
                if let image = screen.image {
                    SearchWorkspace(image: image, onCancel: finish)
                } else {
                    SearchProgress(label: "Opening image")
                        .overlay(alignment: .topTrailing) {
                            Button(action: finish) { CircleTool(icon: "xmark") }
                                .accessibilityLabel("Cancel").padding()
                        }
                }
                #endif
            }
        }
        .background(Ink.background.ignoresSafeArea()).tint(Ink.mint)
        .preferredColorScheme(.dark).privacySensitive()
    }

    private func message(for reason: ImageLoader.ShareFailure) -> String {
        switch reason {
        case .empty, .unsupported:
            #if RINGFIND_DIRECT
            return "No screenshot arrived. In Shortcuts, check that Share with Apps receives the image from Take Screenshot."
            #else
            return "No picture arrived. Share one screenshot or photo with RingFind."
            #endif
        case .multiple: return "More than one picture arrived. Share just one screenshot or photo."
        case .file: return "The temporary file couldn’t be opened. Close this sheet and take a new screenshot."
        case .unavailable: return "The other app didn’t provide the image. Try again or capture a different screen."
        case .unreadable: return "RingFind couldn’t read the image. Try converting the screenshot to PNG in Shortcuts."
        }
    }
}

final class ActionViewController: UIViewController {
    private let screen = SharedScreen()
    private var finished = false
    private var prefetch: Task<UIImage?, Never>?
    private var imageTask: Task<Void, Never>?

    #if RINGFIND_DIRECT
    private static let limit = 1600
    #else
    private static let limit = 2688
    #endif

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(Ink.background)
        overrideUserInterfaceStyle = .dark
        let content = ExtensionContent(screen: screen, retry: { [weak self] in self?.prepareImage() },
                                       finish: { [weak self] in self?.finish() })
        let host = UIHostingController(rootView: content)
        addChild(host)
        host.view.backgroundColor = view.backgroundColor
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard !finished, imageTask == nil, prefetch == nil else { return }
        let items = input
        guard items.contains(where: { $0.attachments?.isEmpty == false }) else { return }
        // Decode in parallel with the iOS presentation. Don't start a search
        // until appearance, when the final set of shared providers is known.
        prefetch = Task { try? await ImageLoader.loadSharedImage(from: items, maximumPixelSize: Self.limit) }
        earlyProviders = items.flatMap { $0.attachments ?? [] }
    }

    private var earlyProviders: [NSItemProvider] = []

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if imageTask == nil { prepareImage() }
    }

    private var input: [NSExtensionItem] {
        extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
    }

    private func prepareImage() {
        guard !finished else { return }
        screen.problem = nil
        imageTask = Task { [weak self] in
            guard let self else { return }
            defer { prefetch = nil; earlyProviders.removeAll() }
            var items = input
            do {
                for _ in 0..<4 where !items.contains(where: { $0.attachments?.isEmpty == false }) {
                    try await Task.sleep(for: .milliseconds(120))
                    items = input
                }
                let providers = items.flatMap { $0.attachments ?? [] }
                let image: UIImage
                if providers.elementsEqual(earlyProviders, by: { $0 === $1 }),
                   let ready = await prefetch?.value {
                    image = ready
                } else {
                    prefetch?.cancel()
                    image = try await ImageLoader.loadSharedImage(from: items, maximumPixelSize: Self.limit)
                }
                try Task.checkCancellation()
                guard !finished else { return }
                screen.image = image
            } catch is CancellationError {
                return
            } catch {
                guard !finished else { return }
                let reason = error as? ImageLoader.ShareFailure ?? .unreadable
                let providers = items.flatMap { $0.attachments ?? [] }
                let types = providers.flatMap(\.registeredTypeIdentifiers).prefix(3)
                    .map { String($0.prefix(42)) }.joined(separator: ", ")
                let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
                let details = "\(reason.rawValue) · Build \(build) · \(providers.count) shared\n\(types)"
                screen.problem = SharedScreen.Problem(reason: reason, details: details)
            }
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        prefetch?.cancel()
        imageTask?.cancel()
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
