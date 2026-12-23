import AppKit
import SwiftUI

// MARK: - The pen

/// One line drawn by hand, in parts of the picture's width and height, so it fits it at any size.
struct Stroke: Codable, Equatable {
    var points: [CGPoint]
}

enum Pen {
    static let red = CGColor(srgbRed: 0.93, green: 0.16, blue: 0.13, alpha: 1)
    /// A line's width on a picture of this size, and with its white edge, which keeps it readable on red and on dark.
    static func width(_ s: CGSize) -> CGFloat { max(3, max(s.width, s.height) * 0.0045) }
    static let edge: CGFloat = 1.55

    /// Pure: a smooth line through the points. y goes down, as on screen. A single point is a dot.
    static func path(_ s: Stroke, in size: CGSize) -> CGPath {
        let p = s.points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        let path = CGMutablePath()
        guard let first = p.first, let last = p.last else { return path }
        path.move(to: first)
        if p.count < 3 { path.addLine(to: CGPoint(x: last.x + 0.01, y: last.y)); return path }
        for i in 1..<(p.count - 1) {
            path.addQuadCurve(to: CGPoint(x: (p[i].x + p[i + 1].x) / 2, y: (p[i].y + p[i + 1].y) / 2), control: p[i])
        }
        path.addLine(to: last)
        return path
    }

    /// The picture with the lines on it, as a PNG of the same size.
    static func draw(_ strokes: [Stroke], on png: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(png as CFData, nil), let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let size = CGSize(width: image.width, height: image.height)
        let space = image.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.draw(image, in: CGRect(origin: .zero, size: size))
        c.translateBy(x: 0, y: size.height)
        c.scaleBy(x: 1, y: -1)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        let w = width(size)
        for s in strokes {
            let p = path(s, in: size)
            for (color, width) in [(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1), w * edge), (red, w)] {
                c.addPath(p); c.setStrokeColor(color); c.setLineWidth(width); c.strokePath()
            }
        }
        guard let out = c.makeImage() else { return nil }
        // The dots per inch come along, or a Retina shot would paste twice as large.
        let info = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] ?? [:]
        let keep = [kCGImagePropertyDPIWidth, kCGImagePropertyDPIHeight].reduce(into: [CFString: Any]()) { $0[$1] = info[$1] }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, out, keep as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

/// The lines over a picture in the large view, and the pen itself while it's out.
struct PenLayer: View {
    let strokes: [Stroke]
    let on: Bool
    let add: (Stroke) -> Void
    @State private var now: Stroke?

    var body: some View {
        GeometryReader { geo in
            let w = Pen.width(geo.size)
            ZStack {
                ForEach(Array((strokes + (now.map { [$0] } ?? [])).enumerated()), id: \.offset) { _, s in
                    let p = Path(Pen.path(s, in: geo.size))
                    p.stroke(.white, style: StrokeStyle(lineWidth: w * Pen.edge, lineCap: .round, lineJoin: .round))
                    p.stroke(Color(cgColor: Pen.red), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    let p = CGPoint(x: min(max(g.location.x / geo.size.width, 0), 1), y: min(max(g.location.y / geo.size.height, 0), 1))
                    if now == nil { now = Stroke(points: [p]) } else if let l = now?.points.last, hypot((p.x - l.x) * geo.size.width, (p.y - l.y) * geo.size.height) > 2 { now?.points.append(p) }
                }
                .onEnded { _ in
                    if let s = now { add(s) }
                    now = nil
                }, including: on ? .all : .none)
            .onContinuousHover { if case .active = $0 { NSCursor.crosshair.set() } else { NSCursor.arrow.set() } }
        }
        .allowsHitTesting(on)
        .accessibilityHidden(true)
    }
}
