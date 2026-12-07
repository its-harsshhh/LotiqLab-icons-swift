import Foundation
import SwiftUI
import Testing
@testable import LotiqLabIcons

/// Draws real frames through SwiftUI. With LQI_RENDER_DIR set, writes them as
/// PNGs (slug_motion_which_frame_style.png) for scripts/lqi-swift-check.mjs,
/// which compares them with Skottie.
@MainActor
@Test func rendersFrames() throws {
    let url = try #require(Bundle.module.url(forResource: "golden", withExtension: "json"))
    let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    let icons = raw["icons"] as! [String: Any]
    let out = ProcessInfo.processInfo.environment["LQI_RENDER_DIR"]
    var drawn = 0
    for (slug, json) in icons {
        let doc = try LqiDocument(data: JSONSerialization.data(withJSONObject: json))
        for (which, anim) in [("play", doc.motions.light.play), ("back", doc.motions.light.back)] {
            guard let anim else { continue }
            for frame in [0, (anim.end / 2).rounded(), anim.rest] {
                for style in [IconLook.Style.outline, .solid] {
                    let layers = evaluate(anim, frame: frame, look: IconLook(style: style))
                    let view = Canvas { ctx, size in
                        LqiRenderer.render(layers, artboard: doc.size, in: &ctx, size: size)
                    }
                    .foregroundStyle(Color.black)
                    .frame(width: 96, height: 96)
                    .background(Color.white)
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 1
                    let image = try #require(renderer.cgImage)
                    #expect(image.width == 96)
                    drawn += 1
                    if let out {
                        let dest = URL(fileURLWithPath: out).appendingPathComponent("\(slug)_light_\(which)_\(Int(frame))_\(style.rawValue).png")
                        let d = try #require(CGImageDestinationCreateWithURL(dest as CFURL, "public.png" as CFString, 1, nil))
                        CGImageDestinationAddImage(d, image, nil)
                        #expect(CGImageDestinationFinalize(d))
                    }
                }
            }
        }
    }
    #expect(drawn > 50)
}
