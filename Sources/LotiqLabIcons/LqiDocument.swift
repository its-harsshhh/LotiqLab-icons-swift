import Foundation

/// A `.lqi` file: one LotiqLab icon, every motion, every look.
/// Format: https://github.com/its-harsshhh/LotiqLab-icons-swift/blob/main/FORMAT.md
public struct LqiDocument: Decodable, Sendable {
    public let format: String
    public let id: String
    public let label: String
    public let size: Double
    public let fps: Double
    /// Two-state icons: the names of the start and end state.
    public let states: [String]?
    public let motions: Motions

    public struct Motions: Decodable, Sendable {
        public let light: Motion
        public let strong: Motion
    }
    public struct Motion: Decodable, Sendable {
        /// The action (two-state icons: start → end state).
        public let play: Anim
        /// Two-state icons: end → start state.
        public let back: Anim?
    }

    public var isTwoState: Bool { states != nil }

    public init(data: Data) throws {
        self = try JSONDecoder().decode(LqiDocument.self, from: data)
        guard format == "lqi/1" else { throw LqiError.unsupportedFormat(format) }
    }
}

public enum LqiError: Error, CustomStringConvertible {
    case unsupportedFormat(String)
    case notFound(String)
    public var description: String {
        switch self {
        case .unsupportedFormat(let f): return "This .lqi file is format \(f); this version of LotiqLabIcons reads lqi/1. Update the package."
        case .notFound(let name): return "No icon called \"\(name)\" in the app. Add it with: npx lotiqlab add \(name)"
        }
    }
}

public struct Anim: Decodable, Sendable {
    public let frames: Double
    public let end: Double
    public let rest: Double
    public let loop: Bool?
    public let layers: [Layer]
    public let pool: [Track]?
}

public struct Layer: Decodable, Sendable {
    public let parent: Int?
    public let ip: Double
    public let op: Double
    public let a: [Double]?
    public let p: Track?
    public let px: Track?
    public let py: Track?
    public let r: Track?
    public let s: [Double]?
    public let o: Track?
    public let paths: [PathTrack]?
    public let paints: [Paint]?
    public let trim: Trim?
    public let masks: [Mask]?
    public let matte: Int?
    public let src: Bool?

    public struct Trim: Decodable, Sendable {
        public let s: Track
        public let e: Track
        public let o: Track
    }
}

public struct PathTrack: Decodable, Sendable {
    public let d: Track
    public let c: Bool
}

public struct Mask: Decodable, Sendable {
    public let d: Track
    public let c: Bool
    public let o: Track?
}

public enum Style: String, Decodable, Sendable {
    case outlineLight = "outline.light"
    case outlineRegular = "outline.regular"
    case outlineBold = "outline.bold"
    case solid
    case tint
}

public struct Paint: Decodable, Sendable {
    public enum Kind: String, Decodable, Sendable { case s, f }
    public enum Width: Decodable, Sendable {
        case value(Double)
        case weight
        public init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let v = try? c.decode(Double.self) { self = .value(v) } else { self = .weight }
        }
    }
    public let k: Kind
    public let style: Style?
    public let o: Track?
    public let w: Width?
}

/// A static value, keyframes, or a reference into the animation's pool.
public indirect enum Track: Decodable, Sendable {
    case value([Double])
    case keys([Key])
    case ref(Int)

    public struct Key: Decodable, Sendable {
        public let t: Double
        public let v: [Double]
        public let e: Ease?
    }

    public enum Ease: Decodable, Sendable {
        case hold
        case cubic([Double])
        case perDimension([[Double]])
        public init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let s = try? c.decode(String.self), s == "h" { self = .hold; return }
            if let one = try? c.decode([Double].self) { self = .cubic(one); return }
            self = .perDimension(try c.decode([[Double]].self))
        }
    }

    private enum CodingKeys: String, CodingKey { case k, r }

    public init(from decoder: Decoder) throws {
        if let v = try? decoder.singleValueContainer().decode([Double].self) {
            self = .value(v)
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let r = try c.decodeIfPresent(Int.self, forKey: .r) { self = .ref(r) } else { self = .keys(try c.decode([Key].self, forKey: .k)) }
    }
}
