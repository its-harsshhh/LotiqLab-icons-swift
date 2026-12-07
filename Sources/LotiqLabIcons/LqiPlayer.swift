import Foundation
import SwiftUI

/// Which frame of which animation an icon shows, over time. Ticks the view
/// only while something moves.
@MainActor
final class LqiPlayer: ObservableObject {
    /// Whether the view needs a new frame every display refresh.
    @Published private(set) var ticking = false

    private var doc: LqiDocument?
    private var motion: LqiDocument.Motion?
    private var on = false

    private enum Mode {
        case rest
        /// One run of `anim` from `start`, then its rest frame.
        case once(anim: Anim, start: Date)
        /// Hover: the action again and again, a beat apart; `until` ends it after the cycle in progress.
        case hover(start: Date, until: Date?)
        /// Loaders: the whole timeline, forever.
        case forever(start: Date)
    }
    private var mode: Mode = .rest
    private var generation = 0

    /// Rest between hover cycles, so a loop reads as the same gesture repeated.
    private let beat = 0.26

    func load(document: LqiDocument, motion: LqiDocument.Motion, on: Bool) {
        doc = document
        self.motion = motion
        self.on = on
        stop()
    }

    private var fps: Double { doc?.fps ?? 60 }
    private var shown: Anim? {
        guard let m = motion else { return nil }
        // Two-state icons rest at the end of the last switch: on → play's rest, off → back's rest.
        if doc?.isTwoState == true { return on ? m.play : (m.back ?? m.play) }
        return m.play
    }

    func frame(at date: Date) -> (Anim, Double) {
        guard let base = shown else { fatalError("LotiqLabIcon drew before it loaded") }
        switch mode {
        case .rest:
            return (base, base.rest)
        case .once(let anim, let start):
            let f = date.timeIntervalSince(start) * fps
            return (anim, f < anim.end ? max(0, f) : anim.rest)
        case .forever(let start):
            let f = date.timeIntervalSince(start) * fps
            return (base, f.truncatingRemainder(dividingBy: base.frames))
        case .hover(let start, let until):
            if let until, date >= until { return (base, base.rest) }
            let cycle = base.end / fps + beat
            let t = date.timeIntervalSince(start).truncatingRemainder(dividingBy: cycle)
            return (base, t * fps < base.end ? t * fps : base.rest)
        }
    }

    // MARK: Playback

    private func stop() {
        generation += 1
        mode = .rest
        ticking = false
    }

    /// Ticks until `date`, then rests (unless something newer started).
    private func tick(until seconds: Double) {
        generation += 1
        let mine = generation
        ticking = true
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds + 0.05) { [weak self] in
            guard let self, self.generation == mine else { return }
            self.mode = .rest
            self.ticking = false
        }
    }

    func playOnce() {
        if doc?.isTwoState == true { return switchTo(!on, animated: true) }
        guard let a = shown else { return }
        if case .hover = mode { return }
        mode = .once(anim: a, start: Date())
        tick(until: a.end / fps)
    }

    func loopForever() {
        generation += 1
        mode = .forever(start: Date())
        ticking = true
    }

    func startHoverLoop() {
        guard shown != nil else { return }
        if case .hover(let start, let until) = mode, until != nil {
            // Back before the cycle ended: keep going from where it is.
            mode = .hover(start: start, until: nil)
        } else if case .hover = mode {
            return
        } else {
            mode = .hover(start: Date(), until: nil)
        }
        generation += 1
        ticking = true
    }

    func stopHoverLoop() {
        guard case .hover(let start, nil) = mode, let a = shown else { return }
        // Let the cycle in progress finish, so the icon settles instead of snapping.
        let cycle = a.end / fps + beat
        let elapsed = Date().timeIntervalSince(start)
        let n = (elapsed / cycle).rounded(.down)
        let motionEnd = start.addingTimeInterval(n * cycle + a.end / fps)
        let until = motionEnd > Date() ? motionEnd : Date()
        mode = .hover(start: start, until: until)
        tick(until: until.timeIntervalSinceNow)
    }

    /// Two-state icons: switch. Others: play once.
    func tap(animated: Bool) {
        if doc?.isTwoState == true { switchTo(!on, animated: animated) } else if animated { playOnce() }
    }

    func switchTo(_ next: Bool, animated: Bool) {
        guard doc?.isTwoState == true, next != on, let m = motion else {
            on = next
            return
        }
        on = next
        guard animated, let a = next ? Optional(m.play) : m.back else {
            stop()
            return
        }
        mode = .once(anim: a, start: Date())
        tick(until: a.end / fps)
    }
}

/// Finds and caches `.lqi` files in a bundle.
enum LqiStore {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: LqiDocument] = [:]

    static func document(named name: String, in bundle: Bundle) -> LqiDocument? {
        let key = "\(bundle.bundlePath)#\(name)"
        lock.lock()
        defer { lock.unlock() }
        if let hit = cache[key] { return hit }
        guard let url = bundle.url(forResource: name, withExtension: "lqi", subdirectory: "LotiqLabIcons") ?? bundle.url(forResource: name, withExtension: "lqi"),
              let data = try? Data(contentsOf: url),
              let doc = try? LqiDocument(data: data)
        else { return nil }
        cache[key] = doc
        return doc
    }
}
