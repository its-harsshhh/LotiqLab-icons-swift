import SwiftUI

/// A LotiqLab animated icon.
///
/// ```swift
/// LotiqLabIcon("bell")                                  // plays on tap and hover
/// LotiqLabIcon("bell", style: .duotone, weight: 1.5)
///     .foregroundStyle(.orange)
///     .frame(width: 24, height: 24)
/// LotiqLabIcon("check", isOn: $done)                    // two states: switches when `done` changes
/// ```
///
/// Add icons to your app with `npx lotiqlab add bell`: it puts `bell.lqi` in a
/// `LotiqLabIcons` folder; add that folder to your target once.
public struct LotiqLabIcon: View {
    public enum Motion: Sendable { case light, strong }
    /// - auto: two-state icons follow `isOn` (or switch on tap), loaders loop, the rest play on tap and hover;
    /// - hover, tap, loop, once (when it appears), none (play from a `LotiqLabIconController`).
    public enum Trigger: Sendable { case auto, hover, tap, loop, once, none }

    private let document: LqiDocument?
    private let name: String
    private let look: IconLook
    private let motion: Motion
    private let trigger: Trigger
    private let isOn: Binding<Bool>?
    private let label: String?
    private let controller: LotiqLabIconController?

    @StateObject private var player = LqiPlayer()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// An icon from the app bundle, by its name ("bell", "cursor-click").
    public init(_ name: String, isOn: Binding<Bool>? = nil, style: IconLook.Style = .outline, weight: Double = 2, motion: Motion = .light, trigger: Trigger = .auto, label: String? = nil, controller: LotiqLabIconController? = nil, bundle: Bundle = .main) {
        self.name = name
        self.document = LqiStore.document(named: name, in: bundle)
        self.look = IconLook(style: style, weight: weight)
        self.motion = motion
        self.trigger = trigger
        self.isOn = isOn
        self.label = label
        self.controller = controller
    }

    /// An icon from a document you loaded yourself.
    public init(document: LqiDocument, isOn: Binding<Bool>? = nil, style: IconLook.Style = .outline, weight: Double = 2, motion: Motion = .light, trigger: Trigger = .auto, label: String? = nil, controller: LotiqLabIconController? = nil) {
        self.name = document.id
        self.document = document
        self.look = IconLook(style: style, weight: weight)
        self.motion = motion
        self.trigger = trigger
        self.isOn = isOn
        self.label = label
        self.controller = controller
    }

    private var resolvedTrigger: Trigger {
        guard trigger == .auto, let doc = document else { return trigger }
        if doc.isTwoState { return isOn == nil ? .tap : .none }
        return anim(doc).loop == true ? .loop : .hover
    }

    private func anim(_ doc: LqiDocument) -> Anim {
        motion == .strong ? doc.motions.strong.play : doc.motions.light.play
    }

    public var body: some View {
        Group {
            if let doc = document {
                TimelineView(.animation(minimumInterval: nil, paused: !player.ticking)) { tl in
                    Canvas(rendersAsynchronously: false) { ctx, size in
                        let (a, frame) = player.frame(at: tl.date)
                        LqiRenderer.render(evaluate(a, frame: frame, look: look), artboard: doc.size, in: &ctx, size: size)
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .contentShape(Rectangle())
                .onAppear { configure(doc) }
                .onChange(of: motion) { _ in configure(doc) }
                .onChange(of: isOn?.wrappedValue ?? false) { on in
                    if isOn != nil { player.switchTo(on, animated: !reduceMotion) }
                }
                .onChange(of: reduceMotion) { _ in configure(doc) }
                .modifier(Gestures(trigger: resolvedTrigger, player: player, reduceMotion: reduceMotion))
                .accessibilityElement()
                .accessibilityLabel(Text(label ?? doc.label))
                .accessibilityAddTraits(.isImage)
            } else {
                Color.clear.aspectRatio(1, contentMode: .fit)
                    .onAppear { assertionFailure(LqiError.notFound(name).description) }
            }
        }
    }

    private func configure(_ doc: LqiDocument) {
        let m = motion == .strong ? doc.motions.strong : doc.motions.light
        player.load(document: doc, motion: m, on: isOn?.wrappedValue ?? false)
        controller?.player = player
        switch resolvedTrigger {
        case .loop where !reduceMotion: player.loopForever()
        case .once where !reduceMotion: player.playOnce()
        default: break
        }
    }
}

private struct Gestures: ViewModifier {
    let trigger: LotiqLabIcon.Trigger
    let player: LqiPlayer
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .onHover { inside in
                guard trigger == .hover, !reduceMotion else { return }
                if inside { player.startHoverLoop() } else { player.stopHoverLoop() }
            }
            // Simultaneous, so the icon never takes the tap from a Button around it.
            .simultaneousGesture(TapGesture().onEnded {
                switch trigger {
                case .hover: if !reduceMotion { player.playOnce() }
                case .tap: player.tap(animated: !reduceMotion)
                default: break
                }
            })
    }
}

/// Plays an icon from your code: pass one to `LotiqLabIcon(controller:)`, then call `play()`.
@MainActor
public final class LotiqLabIconController: ObservableObject {
    weak var player: LqiPlayer?
    public init() {}
    /// Plays the motion once; two-state icons switch.
    public func play() { player?.tap(animated: true) }
}
