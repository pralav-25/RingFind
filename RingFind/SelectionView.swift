import SwiftUI
import UIKit

/// An upright image with a selection in unit coordinates, measured from the top left.
struct SelectionView: View {
    let image: UIImage
    @Binding var selection: CGRect?
    let onStrokeEnd: (CGRect) -> Void

    var body: some View {
        GeometryReader { proxy in
            let factor = min(proxy.size.width / max(image.size.width, 1),
                             proxy.size.height / max(image.size.height, 1))
            let size = CGSize(width: image.size.width * factor, height: image.size.height * factor)
            if size.width > 0 && size.height > 0 {
                Image(uiImage: image)
                    .resizable()
                    .frame(width: size.width, height: size.height)
                    .accessibilityHidden(true)
                    .overlay {
                        // Keep the gesture coordinates local to the image, excluding letterboxing.
                        RegionOverlay(size: size, selection: $selection, onStrokeEnd: onStrokeEnd)
                            .id(ObjectIdentifier(image))
                    }
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
        }
    }
}

private struct RegionOverlay: View {
    let size: CGSize
    @Binding var selection: CGRect?
    let onStrokeEnd: (CGRect) -> Void
    @State private var drag: RegionDrag?
    @GestureState private var touching = false

    private let mint = Color(red: 0.47, green: 1, blue: 0.82)

    private var box: CGRect? {
        selection.map { $0.applying(.init(scaleX: size.width, y: size.height)) }
    }

    var body: some View {
        Canvas { context, canvasSize in
            if let drag, !drag.trail.isEmpty {
                if drag.normalized != nil {
                    // The drawn shape defines a rectangular upload. Preview its
                    // exact outer bounds during the stroke, before touch-up.
                    var mask = Path(CGRect(origin: .zero, size: canvasSize))
                    mask.addRect(drag.rect)
                    context.fill(mask, with: .color(.black.opacity(0.32)), style: FillStyle(eoFill: true))
                    context.stroke(Path(drag.rect), with: .color(.white.opacity(0.9)),
                                   style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
                var trace = Path()
                trace.addLines(drag.trail)
                context.stroke(trace, with: .color(.black.opacity(0.5)),
                               style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                context.stroke(trace, with: .color(mint),
                               style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            } else if let rect = drag?.rect ?? box {
                var shade = Path(CGRect(origin: .zero, size: canvasSize))
                shade.addRect(rect)
                context.fill(shade, with: .color(.black.opacity(0.58)), style: FillStyle(eoFill: true))
                context.stroke(Path(rect), with: .color(.white), lineWidth: 1)

                var brackets = Path()
                let length = min(18, min(rect.width, rect.height) * 0.32)
                for x in [rect.minX, rect.maxX] {
                    for y in [rect.minY, rect.maxY] {
                        brackets.move(to: CGPoint(x: x + (x == rect.minX ? length : -length), y: y))
                        brackets.addLine(to: CGPoint(x: x, y: y))
                        brackets.addLine(to: CGPoint(x: x, y: y + (y == rect.minY ? length : -length)))
                    }
                }
                context.stroke(brackets, with: .color(.black.opacity(0.4)),
                               style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                context.stroke(brackets, with: .color(mint),
                               style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 3)
                .updating($touching) { _, active, _ in active = true }
                .onChanged { value in
                    if drag == nil {
                        drag = RegionDrag(start: value.startLocation, previous: box, size: size)
                    }
                    drag?.update(value.location)
                }
                .onEnded { value in
                    guard var finished = drag else { return }
                    finished.update(value.location)
                    drag = nil
                    // Publish only the final rectangle. The rest of the UI need not redraw per point.
                    selection = finished.normalized
                    if let area = finished.normalized { onStrokeEnd(area) }
                }
        )
        .onChange(of: touching) { _, down in if !down { drag = nil } }
        .onChange(of: size) { _, _ in drag = nil }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(selection == nil ? "Choose a search area" : "Search area selected")
        .accessibilityHint("Drawing sends the framed crop to Google Lens when you lift your finger. With VoiceOver, select the center, adjust with actions, then choose Search.")
        .accessibilityActions {
            Button("Select center") { selection = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5) }
            if selection != nil {
                Button("Move up") { adjust(y: -0.05) }
                Button("Move down") { adjust(y: 0.05) }
                Button("Move left") { adjust(x: -0.05) }
                Button("Move right") { adjust(x: 0.05) }
                Button("Make smaller") { adjust(inset: 0.05) }
                Button("Make larger") { adjust(inset: -0.05) }
                Button("Clear selection") { selection = nil }
            }
        }
    }

    private func adjust(x: CGFloat = 0, y: CGFloat = 0, inset: CGFloat = 0) {
        guard let old = selection else { return }
        var next = old.insetBy(dx: inset, dy: inset).offsetBy(dx: x, dy: y)
        guard next.width >= min(0.09, old.width), next.height >= min(0.09, old.height),
              next.width <= 1, next.height <= 1, next.width < 1 || next.height < 1 else { return }
        next.origin.x = min(max(next.minX, 0), 1 - next.width)
        next.origin.y = min(max(next.minY, 0), 1 - next.height)
        selection = next
    }
}

/// All drag math is in displayed image points. The original box is frozen at touch-down.
struct RegionDrag {
    private enum Mode {
        case trace
        case move(CGRect)
        case resize(CGRect, left: Bool, top: Bool)
    }

    private let mode: Mode
    private let start: CGPoint
    private let size: CGSize
    private static let minimumSide: CGFloat = 12
    private(set) var rect: CGRect
    private(set) var trail: [CGPoint] = []

    init(start: CGPoint, previous: CGRect?, size: CGSize) {
        self.start = start
        self.size = size
        if let previous {
            let left = start.x < previous.midX
            let top = start.y < previous.midY
            let dx = abs(start.x - (left ? previous.minX : previous.maxX))
            let dy = abs(start.y - (top ? previous.minY : previous.maxY))
            // Even small selections keep a movable center between the four hit targets.
            let center = previous.insetBy(dx: previous.width / 3, dy: previous.height / 3)
            if dx <= 22 && dy <= 22 && !center.contains(start) {
                mode = .resize(previous, left: left, top: top)
                rect = previous
                return
            }
            if previous.contains(start) {
                mode = .move(previous)
                rect = previous
                return
            }
        }
        mode = .trace
        rect = CGRect(origin: start, size: .zero)
        trail = [start]
    }

    mutating func update(_ point: CGPoint) {
        let dx = point.x - start.x
        let dy = point.y - start.y
        switch mode {
        case .trace:
            let p = CGPoint(x: min(max(point.x, 0), size.width), y: min(max(point.y, 0), size.height))
            let x = min(rect.minX, p.x)
            let y = min(rect.minY, p.y)
            rect = CGRect(x: x, y: y, width: max(rect.maxX, p.x) - x,
                          height: max(rect.maxY, p.y) - y)
            // Bound the rendering cost of long scribbles without losing any extrema.
            if trail.count >= 512 {
                trail = stride(from: 0, to: trail.count, by: 2).map { trail[$0] }
            }
            trail.append(p)
        case let .move(old):
            rect.origin.x = min(max(old.minX + dx, 0), size.width - old.width)
            rect.origin.y = min(max(old.minY + dy, 0), size.height - old.height)
        case let .resize(old, left, top):
            let w = min(left ? old.maxX : size.width - old.minX,
                        max(Self.minimumSide, old.width + (left ? -dx : dx)))
            let h = min(top ? old.maxY : size.height - old.minY,
                        max(Self.minimumSide, old.height + (top ? -dy : dy)))
            rect = CGRect(x: left ? old.maxX - w : old.minX, y: top ? old.maxY - h : old.minY,
                          width: w, height: h)
        }
    }

    var normalized: CGRect? {
        guard size.width > 0, size.height > 0,
              rect.width >= Self.minimumSide, rect.height >= Self.minimumSide,
              rect.width < size.width || rect.height < size.height else { return nil }
        return rect.applying(.init(scaleX: 1 / size.width, y: 1 / size.height))
    }
}

/// Export a fresh image from the selected pixels only. Invalid input never falls back to a screenshot.
func croppedSelection(from image: UIImage, in normalizedRect: CGRect) -> UIImage? {
    let r = normalizedRect
    guard image.imageOrientation == .up, let bitmap = image.cgImage,
          r.size.width > 0, r.size.height > 0,
          r.minX >= -0.000001, r.minY >= -0.000001,
          r.maxX <= 1.000001, r.maxY <= 1.000001 else { return nil }

    let width = CGFloat(bitmap.width)
    let height = CGFloat(bitmap.height)
    let x = max(0, (r.minX * width).rounded())
    let y = max(0, (r.minY * height).rounded())
    let w = min(width, (r.maxX * width).rounded()) - x
    let h = min(height, (r.maxY * height).rounded()) - y
    guard w > 0, h > 0, w < width || h < height,
          let crop = bitmap.cropping(to: CGRect(x: x, y: y, width: w, height: h)) else { return nil }
    return UIImage(cgImage: crop, scale: image.scale, orientation: .up)
}
