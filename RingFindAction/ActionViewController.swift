import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// iOS hosts this controller over the source app. No URL scheme or request
/// to launch the containing app is needed to view or dismiss the search.
final class ActionViewController: UIViewController {
    private var finished = false
    private var loadProgress: Progress?
    private var imageTask: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        overrideUserInterfaceStyle = .dark
        presentContent(VStack(spacing: 20) {
            ProgressView("Preparing image…")
            Button("Cancel") { [weak self] in self?.finish() }
        })
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        guard providers.count == 1, let provider = providers.first,
              provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
        else { fail(); return }

        let type = provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .image) == true }
            ?? UTType.image.identifier
        loadProgress = provider.loadDataRepresentation(forTypeIdentifier: type) { [weak self] data, _ in
            Task { @MainActor [weak self] in
                guard let self, !self.finished else { return }
                guard let data else { self.fail(); return }
                self.loadProgress = nil
                self.imageTask = Task { [weak self] in
                    do {
                        let image = try await ImageLoader.load(data)
                        guard let self, !self.finished else { return }
                        #if RINGFIND_DIRECT
                        self.presentContent(DirectSearch(image: image) { [weak self] in self?.finish() })
                        #else
                        self.presentContent(SearchWorkspace(image: image) { [weak self] in self?.finish() })
                        #endif
                    } catch { self?.fail() }
                }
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

    private func fail() {
        guard !finished else { return }
        presentContent(ContentUnavailableView {
            Label("Image unavailable", systemImage: "photo")
        } description: {
            Text("Try sharing a single photo or a screenshot from another screen.")
        } actions: {
            Button("Close") { [weak self] in self?.finish() }
        })
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        loadProgress?.cancel()
        imageTask?.cancel()
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
