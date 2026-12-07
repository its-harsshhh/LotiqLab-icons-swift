import SwiftUI

/// Draws a frame of a `.lqi` icon into a SwiftUI canvas, in the foreground style.
enum LqiRenderer {
    static func path(_ p: DrawPath) -> Path {
        var path = Path()
        let v = p.v
        let n = v.count / 6
        guard n > 0 else { return path }
        path.move(to: CGPoint(x: v[0], y: v[1]))
        func seg(_ a: Int, _ b: Int) {
            path.addCurve(
                to: CGPoint(x: v[6 * b], y: v[6 * b + 1]),
                control1: CGPoint(x: v[6 * a] + v[6 * a + 4], y: v[6 * a + 1] + v[6 * a + 5]),
                control2: CGPoint(x: v[6 * b] + v[6 * b + 2], y: v[6 * b + 1] + v[6 * b + 3])
            )
        }
        for k in 1..<max(n, 1) { seg(k - 1, k) }
        if p.closed {
            seg(n - 1, 0)
            path.closeSubpath()
        }
        return path
    }

    /// The visible part of a path for a trim: may wrap past its end, then it is two pieces.
    static func trimmed(_ p: DrawPath, _ trim: (from: Double, to: Double)?) -> Path {
        let base = path(p)
        guard let trim else { return base }
        let len = min(1, trim.to - trim.from)
        if len <= 1e-6 { return Path() }
        if len >= 1 - 1e-6 { return base }
        let a = trim.from - floor(trim.from)
        let b = a + len
        if b <= 1 { return base.trimmedPath(from: a, to: b) }
        var out = base.trimmedPath(from: a, to: 1)
        out.addPath(base.trimmedPath(from: 0, to: b - 1))
        return out
    }

    static func transform(_ m: Matrix) -> CGAffineTransform {
        CGAffineTransform(a: m[0], b: m[1], c: m[2], d: m[3], tx: m[4], ty: m[5])
    }

    static func draw(_ d: DrawLayer, in ctx: inout GraphicsContext, shading: GraphicsContext.Shading) {
        var c = ctx
        c.concatenate(transform(d.matrix))
        // Subtract each mask on its own: together they remove their union
        // (one even-odd clip would let a nested mask, like a letter's hole, cancel out).
        for m in d.masks where m.opacity > 0 {
            var clip = Path(CGRect(x: -1e4, y: -1e4, width: 2e4, height: 2e4))
            clip.addPath(path(DrawPath(v: m.path.v, closed: true)))
            c.clip(to: clip, style: FillStyle(eoFill: true))
        }
        var all = Path()
        for p in d.paths { all.addPath(trimmed(p, d.trim)) }
        for paint in d.paints {
            var pc = c
            pc.opacity = paint.opacity
            if paint.kind == .f {
                pc.fill(all, with: shading, style: FillStyle(eoFill: false))
            } else {
                pc.stroke(all, with: shading, style: StrokeStyle(lineWidth: paint.width ?? 1, lineCap: .round, lineJoin: .round))
            }
        }
    }

    /// Draws `layers` (from `evaluate`) scaled from the icon's artboard to `size`.
    static func render(_ layers: [DrawLayer], artboard: Double, in ctx: inout GraphicsContext, size: CGSize) {
        let side = min(size.width, size.height)
        ctx.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
        ctx.scaleBy(x: side / artboard, y: side / artboard)
        for d in layers {
            guard let matte = d.matte else {
                draw(d, in: &ctx, shading: .foreground)
                continue
            }
            // Inverted alpha matte: the layer, with the matte's shape cut out of it.
            ctx.drawLayer { layer in
                draw(d, in: &layer, shading: .foreground)
                layer.blendMode = .destinationOut
                let cut = matte.paints.isEmpty
                    ? DrawLayer(index: matte.index, matrix: matte.matrix, paths: matte.paths, paints: [DrawPaint(kind: .f, opacity: 1, width: nil)], trim: matte.trim, masks: matte.masks, matte: nil)
                    : matte
                draw(cut, in: &layer, shading: .color(.black))
            }
        }
    }
}
