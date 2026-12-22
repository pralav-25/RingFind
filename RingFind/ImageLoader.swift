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
