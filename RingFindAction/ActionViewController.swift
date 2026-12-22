import SwiftUI
import UIKit

/// iOS hosts this controller over the source app. No URL scheme or request
/// to launch the containing app is needed to view or dismiss the search.
final class ActionViewController: UIViewController {
    private var finished = false
    private var imageTask: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        overrideUserInterfaceStyle = .dark
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Wait for the host's extension context. A sheet dismissal must never
        // trigger another load or send the same screenshot twice.
        if imageTask == nil { prepareImage() }
    }

    private var input: [NSExtensionItem] {
        extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
    }

    private func prepareImage() {
        guard !finished else { return }
        presentContent(VStack(spacing: 20) {
            ProgressView("Preparing image…")
            Button("Cancel") { [weak self] in self?.finish() }
        })
        imageTask = Task { [weak self] in
            var items = self?.input ?? []
            do {
                for _ in 0..<4 where !items.contains(where: { $0.attachments?.isEmpty == false }) {
                    try await Task.sleep(for: .milliseconds(120))
                    items = self?.input ?? []
                }
                let image = try await ImageLoader.loadSharedImage(from: items)
                try Task.checkCancellation()
                guard let self, !self.finished else { return }
                #if RINGFIND_DIRECT
                self.presentContent(DirectSearch(image: image) { [weak self] in self?.finish() })
                #else
                self.presentContent(SearchWorkspace(image: image) { [weak self] in self?.finish() })
                #endif
            } catch is CancellationError {
                return
            } catch {
                self?.fail(error as? ImageLoader.ShareFailure ?? .unreadable, items: items)
            }
        }
    }

    private func presentContent<Content: View>(_ content: Content) {
        for child in children {
            child.willMove(toParent: nil)
            child.view.removeFromSuperview()
            child.removeFromParent()
        }
        let controller = UIHostingController(rootView: content.tint(Ink.mint))
        addChild(controller)
        controller.view.backgroundColor = .black
        controller.view.frame = view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(controller.view)
        controller.didMove(toParent: self)
    }

    private func fail(_ reason: ImageLoader.ShareFailure, items: [NSExtensionItem]) {
        guard !finished else { return }
        let message: String
        switch reason {
        case .empty, .unsupported:
            #if RINGFIND_DIRECT
            message = "No screenshot arrived. In Shortcuts, check that Share with Apps receives the image from Take Screenshot."
            #else
            message = "No picture arrived. Share one screenshot or photo with RingFind."
            #endif
        case .multiple:
            message = "More than one picture arrived. Share just one screenshot or photo."
        case .file:
            message = "The temporary file couldn’t be opened. Close this sheet and take a new screenshot."
        case .unavailable:
            message = "The other app didn’t provide the image. Try again or capture a different screen."
        case .unreadable:
            message = "RingFind couldn’t read the image. Try converting the screenshot to PNG in Shortcuts."
        }

        // Only show counts and format identifiers. No filenames or content.
        let providers = items.flatMap { $0.attachments ?? [] }
        let types = providers.flatMap(\.registeredTypeIdentifiers).prefix(3)
            .map { String($0.prefix(42)) }.joined(separator: ", ")
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        let details = "\(reason.rawValue) · Build \(build) · \(providers.count) shared\n\(types)"
        presentContent(ContentUnavailableView {
            Label("Image unavailable", systemImage: "photo")
        } description: {
            Text(message + " Nothing was sent.")
            Text(details).font(.caption.monospaced()).foregroundStyle(.secondary)
        } actions: {
            if reason != .multiple {
                Button("Retry") { [weak self] in self?.prepareImage() }
            }
            Button("Close") { [weak self] in self?.finish() }
        })
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        imageTask?.cancel()
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
