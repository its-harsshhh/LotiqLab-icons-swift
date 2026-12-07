import Foundation

/// The look an icon is drawn in. Color comes from the SwiftUI foreground style.
public struct IconLook: Equatable, Sendable {
    public enum Style: String, Sendable, CaseIterable { case outline, solid, duotone }
    public var style: Style
    /// Outline weight, 1 to 3. 1.5, 2 and 2.5 are drawn by hand; others scale the regular outline.
    public var weight: Double
    public init(style: Style = .outline, weight: Double = 2) {
        self.style = style
        self.weight = weight
    }
}

/// What a paint's opacity and a "weight" stroke's width are in a look. Same rules as the web.
struct LookValues {
    var opacity: [Style: Double]
    var width: Double

    init(_ look: IconLook) {
        let w = (min(3, max(1, look.weight.isFinite ? look.weight : 2)) * 100).rounded() / 100
        let authored = w == 1.5 || w == 2 || w == 2.5
        let outline = look.style != .solid
        func on(_ named: Double, regular: Bool) -> Double {
            outline && (authored ? w == named : regular) ? 1 : 0
        }
        opacity = [
            .outlineLight: on(1.5, regular: false),
            .outlineRegular: on(2, regular: true),
            .outlineBold: on(2.5, regular: false),
            .solid: look.style == .solid ? 1 : 0,
            .tint: look.style == .duotone ? 0.18 : 0,
        ]
        width = authored ? 2 : w
    }
}

// MARK: - Easing and tracks

@inline(__always) private func bez(_ a: Double, _ b: Double, _ u: Double) -> Double {
    3 * a * u * (1 - u) * (1 - u) + 3 * b * u * u * (1 - u) + u * u * u
}
@inline(__always) private func dbez(_ a: Double, _ b: Double, _ u: Double) -> Double {
    3 * a * (1 - u) * (1 - u) + 6 * (b - a) * u * (1 - u) + 3 * (1 - b) * u * u
}

/// The cubic's y where its x is `x` (Newton, then bisection), like CSS cubic-bezier.
func ease(_ e: [Double], _ x: Double) -> Double {
    let x1 = e[0], y1 = e[1], x2 = e[2], y2 = e[3]
    if x <= 0 { return 0 }
    if x >= 1 { return 1 }
    if x1 == y1 && x2 == y2 { return x }
    var u = x
    for _ in 0..<8 {
        let d = dbez(x1, x2, u)
        if abs(d) < 1e-9 { break }
        let nu = u - (bez(x1, x2, u) - x) / d
        if nu < 0 || nu > 1 { break }
        u = nu
        if abs(bez(x1, x2, u) - x) < 1e-12 { return bez(y1, y2, u) }
    }
    var lo = 0.0, hi = 1.0
    u = x
    for _ in 0..<60 {
        let v = bez(x1, x2, u)
        if abs(v - x) < 1e-12 { break }
        if v < x { lo = u } else { hi = u }
        u = (lo + hi) / 2
    }
    return bez(y1, y2, u)
}

func valueAt(_ t: Track, _ frame: Double, _ pool: [Track]?) -> [Double] {
    switch t {
    case .value(let v): return v
    case .ref(let i): return valueAt(pool![i], frame, nil)
    case .keys(let k):
        if frame <= k[0].t { return k[0].v }
        let last = k[k.count - 1]
        if frame >= last.t { return last.v }
        var i = 0
        while i < k.count - 2 && frame >= k[i + 1].t { i += 1 }
        let a = k[i], b = k[i + 1]
        let x = (frame - a.t) / (b.t - a.t == 0 ? 1 : b.t - a.t)
        let e = a.e ?? .cubic([0, 0, 1, 1])
        if case .hold = e { return a.v }
        return a.v.enumerated().map { d, v in
            let p: Double
            switch e {
            case .cubic(let c): p = ease(c, x)
            case .perDimension(let all): p = ease(all[min(d, all.count - 1)], x)
            case .hold: p = 0
            }
            let to = d < b.v.count ? b.v[d] : v
            return v + (to - v) * p
        }
    }
}

// MARK: - Transforms

/// [a, b, c, d, e, f]: x' = a x + c y + e, y' = b x + d y + f.
public typealias Matrix = [Double]

private func mul(_ m: Matrix, _ n: Matrix) -> Matrix {
    [m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1], m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3], m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5]]
}

private func local(_ l: Layer, _ f: Double, _ pool: [Track]?) -> Matrix {
    let p: [Double] = l.p.map { valueAt($0, f, pool) } ?? [l.px.map { valueAt($0, f, pool)[0] } ?? 0, l.py.map { valueAt($0, f, pool)[0] } ?? 0]
    let r = (l.r.map { valueAt($0, f, pool)[0] } ?? 0) * .pi / 180
    let sx = (l.s?[0] ?? 100) / 100, sy = (l.s?[1] ?? 100) / 100
    let ax = l.a?[0] ?? 0, ay = l.a?[1] ?? 0
    let c = cos(r), s = sin(r)
    return mul([c * sx, s * sx, -s * sy, c * sy, p.count > 0 ? p[0] : 0, p.count > 1 ? p[1] : 0], [1, 0, 0, 1, -ax, -ay])
}

func layerMatrix(_ layers: [Layer], _ i: Int, _ f: Double, _ pool: [Track]?) -> Matrix {
    var m = local(layers[i], f, pool)
    var p = layers[i].parent
    var guardCount = 0
    while let pi = p, guardCount < 64 {
        m = mul(local(layers[pi], f, pool), m)
        p = layers[pi].parent
        guardCount += 1
    }
    return m
}

// MARK: - Draw list

public struct DrawPaint: Equatable {
    public var kind: Paint.Kind
    /// 0–1, the layer's opacity included.
    public var opacity: Double
    public var width: Double?
}

public struct DrawPath: Equatable {
    /// [x, y, inX, inY, outX, outY] per vertex; tangents relative to the vertex.
    public var v: [Double]
    public var closed: Bool
}

public struct DrawMask: Equatable {
    public var path: DrawPath
    public var opacity: Double
}

public final class DrawLayer {
    public let index: Int
    public let matrix: Matrix
    public let paths: [DrawPath]
    public let paints: [DrawPaint]
    /// Visible part of every path as fractions of its length (start may exceed 1 after the offset). Nil: whole path.
    public let trim: (from: Double, to: Double)?
    public let masks: [DrawMask]
    public let matte: DrawLayer?

    init(index: Int, matrix: Matrix, paths: [DrawPath], paints: [DrawPaint], trim: (from: Double, to: Double)?, masks: [DrawMask], matte: DrawLayer?) {
        self.index = index
        self.matrix = matrix
        self.paths = paths
        self.paints = paints
        self.trim = trim
        self.masks = masks
        self.matte = matte
    }
}

func trimSpan(_ l: Layer, _ f: Double, _ pool: [Track]?) -> (from: Double, to: Double)? {
    guard let t = l.trim else { return nil }
    var s = valueAt(t.s, f, pool)[0] / 100
    var e = valueAt(t.e, f, pool)[0] / 100
    if s > e { swap(&s, &e) }
    let o = valueAt(t.o, f, pool)[0] / 360
    return (s + o, e + o)
}

private func drawLayer(_ a: Anim, _ i: Int, _ f: Double, _ look: LookValues) -> DrawLayer? {
    let l = a.layers[i]
    let pool = a.pool
    if f < l.ip || f >= l.op { return nil }
    let lo = (l.o.map { valueAt($0, f, pool)[0] } ?? 100) / 100
    let paints: [DrawPaint] = (l.paints ?? []).compactMap { p in
        let own: Double
        if let style = p.style { own = look.opacity[style] ?? 0 } else { own = (p.o.map { valueAt($0, f, pool)[0] } ?? 100) / 100 }
        var width: Double?
        if p.k == .s {
            switch p.w {
            case .weight?: width = look.width
            case .value(let v)?: width = v
            case nil: width = 1
            }
        }
        let paint = DrawPaint(kind: p.k, opacity: lo * own, width: width)
        return paint.opacity > 0 && (p.k == .f || (width ?? 0) > 0) ? paint : nil
    }
    if paints.isEmpty && l.src != true { return nil }
    let matte = l.matte.flatMap { drawLayer(a, $0, f, look) }
    return DrawLayer(
        index: i,
        matrix: layerMatrix(a.layers, i, f, pool),
        paths: (l.paths ?? []).map { DrawPath(v: valueAt($0.d, f, pool), closed: $0.c) },
        paints: paints,
        trim: trimSpan(l, f, pool),
        masks: (l.masks ?? []).map { DrawMask(path: DrawPath(v: valueAt($0.d, f, pool), closed: $0.c), opacity: ($0.o.map { valueAt($0, f, pool)[0] } ?? 100) / 100) },
        matte: matte
    )
}

/// What to draw at a frame, bottom first.
public func evaluate(_ a: Anim, frame: Double, look: IconLook = IconLook()) -> [DrawLayer] {
    let lk = LookValues(look)
    let f = max(0, min(frame, a.frames - 0.001))
    var out: [DrawLayer] = []
    for i in stride(from: a.layers.count - 1, through: 0, by: -1) {
        if a.layers[i].src == true { continue }
        if let d = drawLayer(a, i, f, lk), !d.paints.isEmpty { out.append(d) }
    }
    return out
}
