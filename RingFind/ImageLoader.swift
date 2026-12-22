import Foundation
import ImageIO
import UIKit

enum ImageLoader {
    enum Failure: Error { case invalidImage }

    /// Read one image, apply EXIF orientation, and cap the decoded bitmap
    /// to keep memory pressure down in an extension.
    static func load(_ data: Data) async throws -> UIImage {
        let decoded = try await Task.detached(priority: .userInitiated) {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: 2688
            ]
            guard !data.isEmpty,
                  let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let bitmap = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            else { throw Failure.invalidImage }
            return bitmap
        }.value
        try Task.checkCancellation()
        return UIImage(cgImage: decoded)
    }
}

import UniformTypeIdentifiers

extension ImageLoader {
    enum ShareFailure: String, Error {
        case empty = "S1"
        case unsupported = "S2"
        case multiple = "S3"
        case unavailable = "S4"
        case unreadable = "S5"
        case file = "S6"
    }

    /// Count pictures, not captions or the different formats of one picture.
    /// Never substitute a photo from the library or the clipboard.
    @MainActor
    static func loadSharedImage(from items: [NSExtensionItem]) async throws -> UIImage {
        try Task.checkCancellation()
        var seen = Set<ObjectIdentifier>()
        let providers = items.flatMap { $0.attachments ?? [] }
            .filter { seen.insert(ObjectIdentifier($0)).inserted }
        guard !providers.isEmpty else { throw ShareFailure.empty }

        let images = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.image.identifier)
                || $0.canLoadObject(ofClass: UIImage.self)
        }
        // Some hosts expose a screenshot only as a temporary file or raw data.
        let generic = [UTType.fileURL, .data, .content, .item].map(\.identifier)
        let candidates = images.isEmpty ? providers.filter {
            $0.registeredTypeIdentifiers.contains(where: generic.contains)
        } : images
        guard let provider = candidates.first else { throw ShareFailure.unsupported }
        guard candidates.count == 1 else { throw ShareFailure.multiple }

        var types = provider.registeredTypeIdentifiers.filter {
            UTType($0)?.conforms(to: .image) == true
        }
        if !images.isEmpty, !types.contains(UTType.image.identifier) {
            types.append(UTType.image.identifier)
        }
        types += provider.registeredTypeIdentifiers.filter { generic.contains($0) }

        var failure = ShareFailure.unavailable
        for type in types where type != UTType.fileURL.identifier {
            try Task.checkCancellation()
            let bytes: Data? = await withCheckedContinuation { result in
                provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in
                    result.resume(returning: data)
                }
            }
            if let bytes {
                if let image = try? await load(bytes) { return image }
                failure = .unreadable
            }
        }

        try Task.checkCancellation()
        if provider.canLoadObject(ofClass: UIImage.self) {
            let object: UIImage? = await withCheckedContinuation { result in
                provider.loadObject(ofClass: UIImage.self) { object, _ in
                    result.resume(returning: object as? UIImage)
                }
            }
            try Task.checkCancellation()
            if let object, let image = normalized(object) { return image }
        }

        for type in types {
            try Task.checkCancellation()
            // Older Shortcuts providers vend a UIImage or URL via loadItem only.
            let item: SharedItem? = await withCheckedContinuation { result in
                provider.loadItem(forTypeIdentifier: type, options: nil) { value, _ in
                    if let url = value as? URL {
                        result.resume(returning: .file(readSharedFile(url)))
                    } else if let image = value as? UIImage {
                        result.resume(returning: .image(image))
                    } else if let data = value as? Data {
                        result.resume(returning: .bytes(data))
                    } else {
                        result.resume(returning: nil)
                    }
                }
            }
            try Task.checkCancellation()
            switch item {
            case .image(let object):
                if let image = normalized(object) { return image }
                failure = .unreadable
            case .file(let bytes?), .bytes(let bytes):
                if let image = try? await load(bytes) { return image }
                failure = .unreadable
            case .file(nil): failure = .file
            case nil: break
            }

            guard type != UTType.fileURL.identifier else { continue }
            try Task.checkCancellation()
            let file: SharedItem? = await withCheckedContinuation { result in
                provider.loadFileRepresentation(forTypeIdentifier: type) { url, _ in
                    // The temporary copy is removed when this callback returns.
                    result.resume(returning: url.map { .file(readSharedFile($0)) })
                }
            }
            if case .file(let bytes) = file {
                if let bytes {
                    if let image = try? await load(bytes) { return image }
                    failure = .unreadable
                } else {
                    failure = .file
                }
            }
        }
        try Task.checkCancellation()
        throw failure
    }

    private enum SharedItem {
        case image(UIImage), file(Data?), bytes(Data)
    }

    private static func readSharedFile(_ url: URL) -> Data? {
        guard url.isFileURL else { return nil }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let info = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              info.isRegularFile == true, let size = info.fileSize,
              size > 0, size <= 64 * 1024 * 1024 else { return nil }
        return try? Data(contentsOf: url, options: .mappedIfSafe)
    }

    @MainActor
    private static func normalized(_ image: UIImage) -> UIImage? {
        let w = image.size.width * image.scale, h = image.size.height * image.scale
        guard w.isFinite, h.isFinite, w > 0, h > 0 else { return nil }
        let factor = min(1, 2688 / max(w, h))
        if image.imageOrientation == .up, factor == 1, let bitmap = image.cgImage {
            return UIImage(cgImage: bitmap)
        }
        let size = CGSize(width: max(1, (w * factor).rounded()), height: max(1, (h * factor).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
