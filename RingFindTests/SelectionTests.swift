import XCTest
import UIKit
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

    func testEmptyImageLoaderRejectsInvalidInput() async {
        do {
            _ = try await ImageLoader.load(Data())
            XCTFail("Expected rejection")
        } catch ImageLoader.Failure.invalidImage {
            // Expected. No default input should replace an unreadable screenshot.
        } catch { XCTFail(error.localizedDescription) }
    }
}
