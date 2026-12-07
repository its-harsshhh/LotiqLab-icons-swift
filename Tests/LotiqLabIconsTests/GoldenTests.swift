import Foundation
import Testing
@testable import LotiqLabIcons

/// The player against the golden samples every LotiqLab player must match
/// (written by the reference player, src/engine/icons/lqi.ts).
struct Golden: Decodable {
    struct Sample: Decodable {
        let slug: String
        let motion: String
        let which: String
        let frame: Double
        let look: Look
        let draw: [Expected]
    }
    struct Look: Decodable {
        let style: String?
        let weight: Double?
    }
    final class Expected: Decodable {
        let index: Int
        let matrix: [Double]
        let paths: [ExpectedPath]
        let paints: [ExpectedPaint]
        let trim: ExpectedTrim?
        let masks: [ExpectedMask]
        let matte: Expected?
    }
    struct ExpectedPath: Decodable { let v: [Double]; let c: Bool }
    struct ExpectedPaint: Decodable { let k: String; let opacity: Double; let width: Double? }
    struct ExpectedTrim: Decodable { let from: Double; let to: Double }
    struct ExpectedMask: Decodable { let v: [Double]; let c: Bool; let opacity: Double }
    let samples: [Sample]
}

private func near(_ a: [Double], _ b: [Double], _ what: String) {
    #expect(a.count == b.count, "\(what): \(a.count) values, expected \(b.count)")
    for (x, y) in zip(a, b) where abs(x - y) > 1e-3 {
        Issue.record("\(what): \(x) ≠ \(y)")
        return
    }
}

private func check(_ got: DrawLayer, _ want: Golden.Expected, _ at: String) {
    #expect(got.index == want.index, "\(at) layer")
    near(got.matrix, want.matrix, "\(at) matrix")
    #expect(got.paths.count == want.paths.count, "\(at) paths")
    for (p, q) in zip(got.paths, want.paths) {
        near(p.v, q.v, "\(at) path")
        #expect(p.closed == q.c)
    }
    #expect(got.paints.count == want.paints.count, "\(at) paints")
    for (p, q) in zip(got.paints, want.paints) {
        #expect(p.kind.rawValue == q.k)
        near([p.opacity, p.width ?? -1], [q.opacity, q.width ?? -1], "\(at) paint")
    }
    #expect((got.trim == nil) == (want.trim == nil), "\(at) trim")
    if let t = got.trim, let u = want.trim { near([t.from, t.to], [u.from, u.to], "\(at) trim") }
    #expect(got.masks.count == want.masks.count, "\(at) masks")
    for (m, n) in zip(got.masks, want.masks) { near(m.path.v + [m.opacity], n.v + [n.opacity], "\(at) mask") }
    #expect((got.matte == nil) == (want.matte == nil), "\(at) matte")
    if let m = got.matte, let n = want.matte { check(m, n, "\(at) matte") }
}

@Test func matchesTheGoldenSamples() throws {
    let url = try #require(Bundle.module.url(forResource: "golden", withExtension: "json"))
    let data = try Data(contentsOf: url)
    let golden = try JSONDecoder().decode(Golden.self, from: data)
    // The icons are under "icons" as full .lqi documents.
    let raw = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    let icons = raw["icons"] as! [String: Any]
    var docs: [String: LqiDocument] = [:]
    for (slug, doc) in icons { docs[slug] = try LqiDocument(data: JSONSerialization.data(withJSONObject: doc)) }
    #expect(golden.samples.count > 100)
    for s in golden.samples {
        let doc = try #require(docs[s.slug])
        let m = s.motion == "strong" ? doc.motions.strong : doc.motions.light
        let anim = try #require(s.which == "back" ? m.back : m.play)
        let look = IconLook(style: IconLook.Style(rawValue: s.look.style ?? "outline")!, weight: s.look.weight ?? 2)
        let got = evaluate(anim, frame: s.frame, look: look)
        let at = "\(s.slug)/\(s.motion)/\(s.which)@\(s.frame)"
        #expect(got.count == s.draw.count, "\(at): \(got.count) layers, expected \(s.draw.count)")
        for (g, w) in zip(got, s.draw) { check(g, w, at) }
    }
}

@Test func easesLikeCSS() {
    #expect(abs(ease([0.42, 0, 0.58, 1], 0.5) - 0.5) < 1e-9)
    #expect(ease([0.25, 0.1, 0.25, 1], 0) == 0)
    #expect(ease([0.25, 0.1, 0.25, 1], 1) == 1)
}

@Test func mapsLooks() {
    #expect(LookValues(IconLook(weight: 1.5)).opacity[.outlineLight] == 1)
    #expect(LookValues(IconLook(weight: 2.7)).width == 2.7)
    #expect(LookValues(IconLook(style: .solid)).opacity[.solid] == 1)
    #expect(LookValues(IconLook(style: .duotone)).opacity[.tint] == 0.18)
}

@Test func refusesAnotherFormat() {
    let data = Data(#"{"format":"lqi/9","id":"x","label":"X","size":32,"fps":60,"motions":{"light":{"play":{"frames":1,"end":0,"rest":0,"layers":[]}},"strong":{"play":{"frames":1,"end":0,"rest":0,"layers":[]}}}}"#.utf8)
    #expect(throws: LqiError.self) { try LqiDocument(data: data) }
}
