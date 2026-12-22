import XCTest
import UIKit
import UniformTypeIdentifiers
@testable import RingFind

final class SelectionTests: XCTestCase {
    private let size = CGSize(width: 300, height: 600)
    private let box = CGRect(x: 100, y: 200, width: 100, height: 60)

    func testClosedStrokeUsesAllExtrema() throws {
        var drag = RegionDrag(start: CGPoint(x: 150, y: 120), previous: nil, size: size)
        drag.update(CGPoint(x: 240, y: 300))
        drag.update(CGPoint(x: 150, y: 480))
        drag.update(CGPoint(x: 60, y: 300))
        drag.update(CGPoint(x: 150, y: 120))
        let region = try XCTUnwrap(drag.normalized)
        XCTAssertEqual(region.minX, 0.2, accuracy: 0.00001)
        XCTAssertEqual(region.minY, 0.2, accuracy: 0.00001)
        XCTAssertEqual(region.width, 0.6, accuracy: 0.00001)
        XCTAssertEqual(region.height, 0.6, accuracy: 0.00001)
    }

    func testNewDragOutsideBoxRedrawsAndClipsToImage() {
        var drag = RegionDrag(start: CGPoint(x: 265, y: 400), previous: box, size: size)
        drag.update(CGPoint(x: -50, y: 675))
        XCTAssertEqual(drag.rect, CGRect(x: 0, y: 400, width: 265, height: 200))
        XCTAssertNotNil(drag.normalized)
    }

    func testMoveClampsWithoutShrinking() {
        var drag = RegionDrag(start: CGPoint(x: 155, y: 225), previous: box, size: size)
        drag.update(CGPoint(x: -30, y: 700))
        XCTAssertEqual(drag.rect, CGRect(x: 0, y: 540, width: 100, height: 60))
    }

    func testCornerResizeUsesInitialOffsetAndLocksOppositeCorner() {
        var drag = RegionDrag(start: CGPoint(x: 106, y: 201), previous: box, size: size)
        drag.update(CGPoint(x: 96, y: 141))
        XCTAssertEqual(drag.rect, CGRect(x: 90, y: 140, width: 110, height: 120))
        drag.update(CGPoint(x: 300, y: 600))
        XCTAssertEqual(drag.rect.maxX, box.maxX)
        XCTAssertEqual(drag.rect.maxY, box.maxY)
        XCTAssertGreaterThan(drag.rect.width, 0)
        XCTAssertGreaterThan(drag.rect.height, 0)
    }

    func testTapsAndWholeFrameAreRejected() {
        var drag = RegionDrag(start: .zero, previous: nil, size: size)
        XCTAssertNil(drag.normalized)
        drag.update(CGPoint(x: 3, y: 4))
        XCTAssertNil(drag.normalized)
        drag.update(CGPoint(x: 300, y: 600))
        XCTAssertNil(drag.normalized)
    }

    @MainActor
    func testCropUsesOriginalPixelsAndTopLeftOrigin() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        let source = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 80),
                                             format: format).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 80))
            UIColor.red.setFill()
            context.fill(CGRect(x: 20, y: 0, width: 20, height: 20))
        }
        let rect = CGRect(x: 0.5, y: 0, width: 0.5, height: 0.25)
        let crop = try XCTUnwrap(croppedSelection(from: source, in: rect))
        let image = try XCTUnwrap(crop.cgImage)
        XCTAssertEqual(image.width, 60)
        XCTAssertEqual(image.height, 60)
        XCTAssertEqual(crop.scale, 3)

        let sample = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
                                             bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        sample.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let rgba = try XCTUnwrap(sample.data).assumingMemoryBound(to: UInt8.self)
        XCTAssertGreaterThan(rgba[0], 230)
        XCTAssertLessThan(rgba[2], 25)

        for badRegion in [CGRect.zero, .null, .infinite,
                          CGRect(x: 0, y: 0, width: 1, height: 1),
                          CGRect(x: 0, y: 0, width: 0.9999, height: 1),
                          CGRect(x: 0.9, y: 0.5, width: 0.4, height: 0.1),
                          CGRect(x: 0.5, y: 0, width: -0.1, height: 0.3)] {
            XCTAssertNil(croppedSelection(from: source, in: badRegion))
        }
    }
}

final class SharedImageTests: XCTestCase {
    @MainActor
    private func sample(width: CGFloat = 31, height: CGFloat = 17) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: width, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    private func item(_ attachments: NSItemProvider...) -> NSExtensionItem {
        let value = NSExtensionItem()
        value.attachments = attachments
        return value
    }

    private func pngProvider(_ data: Data) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier,
                                            visibility: .all) { complete in
            complete(data, nil)
            return nil
        }
        return provider
    }

    @MainActor
    private func assertRejected(_ items: [NSExtensionItem],
                                file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await ImageLoader.loadSharedImage(from: items)
            XCTFail("Expected the receiver to reject this input", file: file, line: line)
        } catch is CancellationError {
            XCTFail("Unexpected cancellation", file: file, line: line)
        } catch {
            // Decoding and provider errors may differ across OS versions.
        }
    }

    @MainActor
    func testRejectsEmptyShareAndEmptyItem() async {
        await assertRejected([])
        await assertRejected([item()])
    }

    @MainActor
    func testImageWithExtraTextAttachment() async throws {
        let text = NSItemProvider(object: "Caption" as NSString)
        let image = NSItemProvider(object: sample())
        let received = try await ImageLoader.loadSharedImage(from: [item(text, image)])
        XCTAssertEqual(received.cgImage?.width, 31)
        XCTAssertEqual(received.cgImage?.height, 17)
    }

    @MainActor
    func testReadsPNGDataAfterIrrelevantItems() async throws {
        let data = try XCTUnwrap(sample(width: 23).pngData())
        let text = NSItemProvider(object: "Caption" as NSString)
        let received = try await ImageLoader.loadSharedImage(from: [
            item(), item(text), item(pngProvider(data))
        ])
        XCTAssertEqual(received.cgImage?.width, 23)
        XCTAssertEqual(received.cgImage?.height, 17)
    }

    @MainActor
    func testDirectDownsamplesPortraitWhileManualAndPickerRetainDetail() async throws {
        let data = try XCTUnwrap(sample(width: 1320, height: 2868).pngData())
        let direct = try await ImageLoader.loadSharedImage(from: [item(pngProvider(data))],
                                                           maximumPixelSize: 1600)
        let reduced = try XCTUnwrap(direct.cgImage)
        XCTAssertEqual(reduced.height, 1600)
        XCTAssertEqual(Double(reduced.width), 1320.0 * 1600 / 2868, accuracy: 1)

        let manual = try await ImageLoader.loadSharedImage(from: [item(pngProvider(data))])
        let full = try XCTUnwrap(manual.cgImage)
        XCTAssertEqual(full.height, 2688)
        XCTAssertEqual(Double(full.width), 1320.0 * 2688 / 2868, accuracy: 1)
        let picker = try await ImageLoader.load(data)
        XCTAssertEqual(picker.cgImage?.width, full.width)
        XCTAssertEqual(picker.cgImage?.height, full.height)
    }

    @MainActor
    func testDirectCapsLandscapeScreenshotAndPreservesSmallImages() async throws {
        let provider = NSItemProvider(object: sample(width: 2556, height: 1179))
        let direct = try await ImageLoader.loadSharedImage(from: [item(provider)],
                                                           maximumPixelSize: 1600)
        let bitmap = try XCTUnwrap(direct.cgImage)
        XCTAssertEqual(bitmap.width, 1600)
        XCTAssertEqual(Double(bitmap.height), 1179.0 * 1600 / 2556, accuracy: 1)

        let data = try XCTUnwrap(sample(width: 47).pngData())
        let small = try await ImageLoader.loadSharedImage(from: [item(pngProvider(data))],
                                                          maximumPixelSize: 1600)
        XCTAssertEqual(small.cgImage?.width, 47)
        XCTAssertEqual(small.cgImage?.height, 17)
    }

    @MainActor
    func testCancelledDirectShareStopsBeforeReadingProvider() async {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier,
                                            visibility: .all) { complete in
            XCTFail("Cancelled request read the image")
            complete(nil, ImageLoader.Failure.invalidImage)
            return nil
        }
        // Both tasks are main-actor isolated, so cancellation precedes the first read.
        let request = Task { @MainActor in
            try await ImageLoader.loadSharedImage(from: [item(provider)], maximumPixelSize: 1600)
        }
        request.cancel()
        do {
            _ = try await request.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {
            return
        } catch { XCTFail(error.localizedDescription) }
    }

    @MainActor
    func testReadsFileRepresentation() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathExtension("png")
        let bytes = try XCTUnwrap(sample(width: 43).pngData())
        try bytes.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let source = NSItemProvider()
        source.registerFileRepresentation(forTypeIdentifier: UTType.png.identifier,
                                          fileOptions: [], visibility: .all) { complete in
            complete(url, false, nil)
            return nil
        }
        let received = try await ImageLoader.loadSharedImage(from: [item(source)])
        XCTAssertEqual(received.cgImage?.width, 43)
        XCTAssertEqual(received.cgImage?.height, 17)
    }

    @MainActor
    func testRejectsMultipleImagesWithinOrAcrossItems() async throws {
        let first = pngProvider(try XCTUnwrap(sample(width: 19).pngData()))
        let second = pngProvider(try XCTUnwrap(sample(width: 29).pngData()))
        await assertRejected([item(first, second)])
        await assertRejected([item(first), item(second)])
    }

    @MainActor
    func testRejectsUnsupportedTextAndCorruptPNG() async {
        await assertRejected([item(NSItemProvider(object: "Caption" as NSString))])
        await assertRejected([item(pngProvider(Data([0x89, 0x50, 0x4E, 0x47])))])
    }
}

final class RequestTests: XCTestCase {
    @MainActor
    func testOnlySelectionAppearsInMultipartBody() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let original = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 110),
                                               format: format).image { context in
            UIColor.green.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 110))
            UIColor.red.setFill()
            context.fill(CGRect(x: 10, y: 11, width: 20, height: 33))
        }
        let area = CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3)
        let crop = try XCTUnwrap(croppedSelection(from: original, in: area))
        let upload = try XCTUnwrap(LensUpload(crop: crop))
        XCTAssertEqual(upload.scope, .crop)
        let request = upload.request
        XCTAssertEqual(request.url?.scheme, "https")
        XCTAssertEqual(request.url?.host, "lens.google.com")
        XCTAssertEqual(request.url?.path, "/v3/upload")
        XCTAssertEqual(request.httpMethod, "POST")
        let type = try XCTUnwrap(request.value(forHTTPHeaderField: "Content-Type"))
        let boundary = try XCTUnwrap(type.components(separatedBy: "boundary=").last)
        let body = try XCTUnwrap(request.httpBody)
        let start = try XCTUnwrap(body.range(of: Data("\r\n\r\n".utf8))).upperBound
        let header = String(decoding: body.prefix(start), as: UTF8.self)
        XCTAssertTrue(header.hasPrefix("--\(boundary)\r\n"))
        XCTAssertTrue(header.contains("name=\"encoded_image\""))
        let end = try XCTUnwrap(body.range(of: Data("\r\n--\(boundary)--\r\n".utf8)))
        XCTAssertEqual(end.upperBound, body.endIndex)
        let bytes = body.subdata(in: start..<end.lowerBound)
        XCTAssertEqual(Array(bytes.prefix(2)), [0xff, 0xd8])
        XCTAssertEqual(Array(bytes.suffix(2)), [0xff, 0xd9])
        let decoded = try XCTUnwrap(UIImage(data: bytes)?.cgImage)
        XCTAssertEqual(decoded.width, 20)
        XCTAssertEqual(decoded.height, 33)
    }

    @MainActor
    func testExplicitFullImageKeepsAspectRatioAndCapsLongEdge() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let original = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 2000),
                                               format: format).image { context in
            UIColor.green.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 900, height: 2000))
        }
        let upload = try XCTUnwrap(LensUpload(fullImage: original))
        XCTAssertEqual(upload.scope, .fullImage)
        XCTAssertEqual(upload.request.url?.absoluteString, "https://lens.google.com/v3/upload")
        XCTAssertEqual(upload.request.httpMethod, "POST")
        let body = try XCTUnwrap(upload.request.httpBody)
        let start = try XCTUnwrap(body.range(of: Data("\r\n\r\n".utf8))).upperBound
        let header = String(decoding: body.prefix(start), as: UTF8.self)
        XCTAssertTrue(header.contains("name=\"encoded_image\"; filename=\"image.jpg\""))
        let edge = try XCTUnwrap(body.range(of: Data("\r\n--RingFind-".utf8))).lowerBound
        let decoded = try XCTUnwrap(UIImage(data: body.subdata(in: start..<edge))?.cgImage)
        XCTAssertEqual(decoded.width, 720)
        XCTAssertEqual(decoded.height, 1600)
        XCTAssertNil(LensUpload(fullImage: UIImage()))
    }

    @MainActor
    func testBackgroundPreparationPreservesFullUploadAndChecksCancellation() async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 48)).image { ctx in
            UIColor.orange.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 32, height: 48))
        }
        let result = await LensUpload.prepareFullImage(image)
        let prepared = try XCTUnwrap(result)
        XCTAssertEqual(prepared.scope, .fullImage)
        XCTAssertEqual(prepared.request.httpMethod, "POST")
        XCTAssertEqual(prepared.request.url?.absoluteString, "https://lens.google.com/v3/upload")
        XCTAssertFalse(try XCTUnwrap(prepared.request.httpBody).isEmpty)

        let task = Task { () -> LensUpload? in
            withUnsafeCurrentTask { $0?.cancel() }
            return await LensUpload.prepareFullImage(image)
        }
        let cancelled = await task.value
        XCTAssertNil(cancelled)
    }

    func testEmptyImageLoaderRejectsInvalidInput() async {
        do {
            _ = try await ImageLoader.load(Data())
            XCTFail("Expected rejection")
        } catch ImageLoader.Failure.invalidImage {
            // Expected. No default input should replace an unreadable screenshot.
        } catch { XCTFail(error.localizedDescription) }
    }
}
