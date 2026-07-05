import Foundation
import SwiftUI

// MARK: - ParticleEngineView

/// F10: the unified weather particle engine (PRD §5.2 / §6.11, CLAUDE.md motion rules).
///
/// A single `TimelineView` (≤ 30 Hz) drives a single `Canvas`; all five weather
/// states render through this one pipeline and differ ONLY in `ParticleRecipe`
/// data — there are no per-state animation views. Rendering performs position
/// and opacity changes only: no blur, no glow, no scaling, no materials. The
/// layer is purely decorative, hidden from the accessibility tree, and never
/// intercepts touches.
///
/// Freeze policy (evaluated FIRST, before any animation work): a deterministic
/// static frame — seeded particle layout at simulation time zero, no motion,
/// no flash — is rendered whenever ANY of the following holds:
///   1. Always-On Display is active (`\.isLuminanceReduced`),
///   2. system Reduce Motion is on (`\.accessibilityReduceMotion`),
///   3. Low Power Mode is enabled (`ProcessInfo`).
///
/// State switching (documented choice): a sequential fade on the SAME
/// pre-allocated pool — the old recipe fades fully out over 0.75 s, the pool
/// is re-seeded for the new recipe at the midpoint, then fades in over 0.75 s
/// (1.5 s total, satisfying the ≥ 1 s cross-fade of PRD §6.11 detail 4).
/// Because only one recipe is ever drawn at a time, the on-screen particle
/// count can never exceed the hard cap of 12 during a transition.
struct ParticleEngineView: View {
    let state: ParticleState

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @State private var isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var simulation = ParticleSimulation()

    init(state: ParticleState) {
        self.state = state
    }

    /// Freeze decision — checked before any animation path runs.
    private var isFrozen: Bool {
        isLuminanceReduced || accessibilityReduceMotion || isLowPowerModeEnabled
    }

    var body: some View {
        let frozen = isFrozen
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: frozen)) { timeline in
            Canvas { context, size in
                // Freeze branch FIRST (CLAUDE.md): deterministic static frame.
                if frozen {
                    simulation.drawFrozenFrame(state: state, context: &context, size: size)
                } else {
                    simulation.drawAnimatedFrame(
                        state: state,
                        time: timeline.date.timeIntervalSinceReferenceDate,
                        context: &context,
                        size: size
                    )
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .task {
            // Low Power Mode has no SwiftUI Environment key; observe power
            // state changes so the freeze branch engages without waiting for
            // an unrelated body refresh. Elements are mapped to a Sendable
            // value before they reach this main-actor task.
            let changes = NotificationCenter.default
                .notifications(named: .NSProcessInfoPowerStateDidChange)
                .map { _ in true }
            for await _ in changes {
                isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }
}

// MARK: - ParticleSimulation

/// Fixed-pool particle simulation backing `ParticleEngineView`.
///
/// Concurrency: intentionally NOT Sendable and needs no isolation annotation —
/// each instance is owned by exactly one view via `@State` and is only touched
/// from the main-actor render path (`Canvas` renders synchronously). It must
/// never be shared across concurrency domains.
///
/// Performance contract (PRD §6.11 detail 2 — zero per-frame heap allocation):
/// - The pool is a single `ContiguousArray` of 12 `Particle` structs allocated
///   once in `init`; it never grows, and per-frame work mutates elements in
///   place, driven by the timeline date.
/// - Palette colors are resolved into cached `GraphicsContext.Shading` values
///   once per recipe change, never per frame.
/// - Per-frame drawing uses only `Path(ellipseIn:)` / `Path(roundedRect:...)`
///   (inline path storage, no heap) plus transform/opacity mutation on the
///   `GraphicsContext` value. Single draw pass per frame.
/// - All randomness is deterministic per-particle seeding (SplitMix64 over the
///   particle index and a stable per-state salt) — never Date-based per frame.
final class ParticleSimulation {
    // MARK: Particle

    private struct Particle {
        // Seeded once per recipe change (deterministic hash of index):
        var spawnX: Double = 0 // 0...1, normalized within the spawn zone
        var spawnY: Double = 0 // 0...1, normalized within the spawn zone
        var size: Double = 0 // pt; dot/disc diameter (unused for dashes)
        var speed: Double = 0 // pt/s vertical speed magnitude
        var phase: Double = 0 // radians; de-synchronizes sway and breathing
        var opacityBias: Double = 0 // 0...1 position inside opacityRange
        // Mutated in place every frame from the timeline date:
        var x: Double = 0
        var y: Double = 0
        var opacity: Double = 0
    }

    // MARK: State

    /// Pre-allocated pool sized to the hard cap (12); never grows.
    private var pool: ContiguousArray<Particle>
    private var activeCount = 0
    private var recipe: ParticleRecipe = .clear
    private var displayedState: ParticleState?
    /// Largest particle extent; wrap-around happens fully off-screen.
    private var wrapMargin: Double = 0

    /// Palette colors resolved once per recipe change — never per frame.
    private var bodyShading: GraphicsContext.Shading = .color(.clear)
    private var flashShading: GraphicsContext.Shading = .color(.clear)

    // Sequential-fade transition bookkeeping (see ParticleEngineView docs).
    private var pendingState: ParticleState?
    private var transitionStart: TimeInterval = 0
    /// Simulation clock origin; rebases absolute time for numeric hygiene.
    private var timeOrigin: TimeInterval = .nan

    private static let fadeHalfDuration: TimeInterval = 0.75

    init() {
        pool = ContiguousArray(repeating: Particle(), count: ParticleRecipe.maxOnScreenParticles)
    }

    // MARK: Frame entry points

    /// Renders the animated frame for `state` at the timeline's `time`.
    func drawAnimatedFrame(
        state: ParticleState,
        time absoluteTime: TimeInterval,
        context: inout GraphicsContext,
        size: CGSize
    ) {
        if timeOrigin.isNaN { timeOrigin = absoluteTime }
        let t = absoluteTime - timeOrigin

        if displayedState == nil {
            configure(for: state)
        }

        // Begin (or retarget) a transition when the requested state differs
        // from the one the pool is showing or fading toward. The fade-out
        // resumes from the current fade level so retargeting never jumps.
        let target = pendingState ?? displayedState
        if state != target {
            let currentFade = fadeLevel(at: t)
            pendingState = state
            transitionStart = t - (1 - currentFade) * Self.fadeHalfDuration
        }

        var fade = 1.0
        if let pending = pendingState {
            let elapsed = t - transitionStart
            if elapsed < Self.fadeHalfDuration {
                // Phase 1: old recipe fades out.
                fade = max(0, 1 - elapsed / Self.fadeHalfDuration)
            } else {
                // Phase 2: re-seed the same pool once, then fade the new recipe in.
                if displayedState != pending {
                    configure(for: pending)
                }
                fade = min(1, (elapsed - Self.fadeHalfDuration) / Self.fadeHalfDuration)
                if fade >= 1 {
                    pendingState = nil
                    fade = 1
                }
            }
        }

        advance(to: t, in: size)
        drawPool(into: &context, fadeMultiplier: fade)
        drawFlash(at: t, into: &context, size: size, fadeMultiplier: fade)
    }

    /// Renders the deterministic static frame: seeded layout at simulation
    /// time zero, full recipe opacity, no motion, no transition, no flash.
    func drawFrozenFrame(state: ParticleState, context: inout GraphicsContext, size: CGSize) {
        pendingState = nil
        if displayedState != state {
            configure(for: state)
        }
        advance(to: 0, in: size)
        drawPool(into: &context, fadeMultiplier: 1)
    }

    // MARK: Recipe configuration

    private func configure(for state: ParticleState) {
        let newRecipe = ParticleRecipe.recipe(for: state)
        assert(
            newRecipe.totalParticleCount <= ParticleRecipe.maxOnScreenParticles,
            "F10 hard cap (12) exceeded by recipe for \(state)"
        )
        recipe = newRecipe
        displayedState = state
        activeCount = min(newRecipe.particleCount, pool.count)

        // Resolve Palette tokens once per recipe change.
        bodyShading = .color(newRecipe.colorToken.color())
        if let flash = newRecipe.flashOverlay {
            flashShading = .color(flash.colorToken.color())
        }

        switch newRecipe.shape {
        case .dot(let sizeRange), .disc(let sizeRange):
            wrapMargin = sizeRange.upperBound
        case .dash(_, let length), .flash(_, let length):
            wrapMargin = length
        }

        // Deterministic per-particle seeding: a pure function of (state, index).
        let salt = Self.salt(for: state)
        for index in 0..<activeCount {
            let seed = Self.splitMix64(salt &+ UInt64(index) &* 0x9E37_79B9_7F4A_7C15)
            pool[index].spawnX = Self.unitRandom(seed, stream: 0)
            pool[index].spawnY = Self.unitRandom(seed, stream: 1)
            pool[index].phase = Self.unitRandom(seed, stream: 2) * 2 * .pi
            pool[index].opacityBias = Self.unitRandom(seed, stream: 3)
            pool[index].speed = Self.lerp(newRecipe.fallSpeedRange, Self.unitRandom(seed, stream: 4))
            switch newRecipe.shape {
            case .dot(let sizeRange), .disc(let sizeRange):
                pool[index].size = Self.lerp(sizeRange, Self.unitRandom(seed, stream: 5))
            case .dash, .flash:
                pool[index].size = 0
            }
        }
    }

    // MARK: Per-frame update (mutates the pool in place; no allocation)

    private func advance(to t: TimeInterval, in size: CGSize) {
        guard size.width > 0, size.height > 0, activeCount > 0 else { return }
        let zone = Self.zoneRect(recipe.spawnZone, in: size)
        let margin = wrapMargin
        let twoPi = 2.0 * Double.pi

        for index in 0..<activeCount {
            let spawnX = pool[index].spawnX
            let spawnY = pool[index].spawnY
            let speed = pool[index].speed
            let phase = pool[index].phase

            // Vertical: wrap through the zone so fallers respawn at the top
            // and floaters respawn at the bottom.
            let y: Double
            if speed > 0 {
                let travel = zone.height + 2 * margin
                var progress = (spawnY * travel + speed * t).truncatingRemainder(dividingBy: travel)
                if progress < 0 { progress += travel }
                y = recipe.upwardFloat
                    ? zone.maxY + margin - progress
                    : zone.minY - margin + progress
            } else {
                y = zone.minY + spawnY * zone.height
            }

            // Horizontal: constant drift wraps at the edges; sway is additive.
            var x: Double
            if recipe.horizontalDrift != 0 {
                let travel = zone.width + 2 * margin
                var progress = (spawnX * travel + recipe.horizontalDrift * t)
                    .truncatingRemainder(dividingBy: travel)
                if progress < 0 { progress += travel }
                x = zone.minX - margin + progress
            } else {
                x = zone.minX + spawnX * zone.width
            }
            if recipe.swayAmplitude != 0 {
                x += recipe.swayAmplitude * sin(twoPi * recipe.swayFrequency * t + phase)
            }

            // Opacity: breathing oscillates across the recipe range; otherwise
            // each particle keeps its seeded level inside the range.
            let lower = recipe.opacityRange.lowerBound
            let span = recipe.opacityRange.upperBound - lower
            let opacity: Double
            if recipe.breathingPeriod > 0 {
                let breath = 0.5 + 0.5 * sin(twoPi / recipe.breathingPeriod * t + phase)
                opacity = lower + span * breath
            } else {
                opacity = lower + span * pool[index].opacityBias
            }

            pool[index].x = x
            pool[index].y = y
            pool[index].opacity = opacity
        }
    }

    // MARK: Drawing (single pass; position + opacity only)

    private func drawPool(into context: inout GraphicsContext, fadeMultiplier: Double) {
        guard fadeMultiplier > 0, activeCount > 0 else { return }
        switch recipe.shape {
        case .dot, .disc:
            for index in 0..<activeCount {
                let particle = pool[index]
                let radius = particle.size / 2
                context.opacity = particle.opacity * fadeMultiplier
                context.fill(
                    Path(ellipseIn: CGRect(
                        x: particle.x - radius,
                        y: particle.y - radius,
                        width: particle.size,
                        height: particle.size
                    )),
                    with: bodyShading
                )
            }
        case .dash(let width, let length), .flash(let width, let length):
            // Dashes are drawn along the velocity vector: rotate the vertical
            // dash by each particle's wind angle atan2(drift, fallSpeed).
            let rect = CGRect(x: -width / 2, y: -length / 2, width: width, height: length)
            for index in 0..<activeCount {
                let particle = pool[index]
                let angle = atan2(recipe.horizontalDrift, particle.speed)
                context.opacity = particle.opacity * fadeMultiplier
                let savedTransform = context.transform
                context.translateBy(x: particle.x, y: particle.y)
                context.rotate(by: .radians(-angle))
                context.fill(Path(roundedRect: rect, cornerRadius: width / 2), with: bodyShading)
                context.transform = savedTransform
            }
        }
        context.opacity = 1
    }

    private func drawFlash(
        at t: TimeInterval,
        into context: inout GraphicsContext,
        size: CGSize,
        fadeMultiplier: Double
    ) {
        guard let flash = recipe.flashOverlay, fadeMultiplier > 0 else { return }
        guard size.width > 0, size.height > 0 else { return }

        // Deterministic schedule derived from the timeline clock: cycle k
        // fires at k·mid + jitter(k), where mid is the midpoint of the
        // interval range and the seeded jitter spans half the range width, so
        // consecutive flashes are always intervalRange (4-6 s) apart.
        let mid = (flash.intervalRange.lowerBound + flash.intervalRange.upperBound) / 2
        let jitterSpan = (flash.intervalRange.upperBound - flash.intervalRange.lowerBound) / 2
        let cycle = (t / mid).rounded(.down)
        guard cycle >= 1 else { return } // no flash in the first cycle after start
        let cycleSeed = Self.splitMix64(0xF1A5_00FF &+ UInt64(cycle) &* 0x9E37_79B9_7F4A_7C15)
        let fireTime = cycle * mid + Self.unitRandom(cycleSeed, stream: 0) * jitterSpan
        let dt = t - fireTime
        guard dt >= 0, dt <= flash.lifetime else { return }

        // Triangular envelope: 0 → peak → 0 across the ≤ 150 ms lifetime.
        let envelope = 1 - abs(2 * dt / flash.lifetime - 1)
        // Tiny area near the upper third; position seeded per cycle.
        let x = size.width * (0.25 + 0.5 * Self.unitRandom(cycleSeed, stream: 1))
        let y = size.height * (0.10 + 0.20 * Self.unitRandom(cycleSeed, stream: 2))

        context.opacity = flash.peakOpacity * envelope * fadeMultiplier
        context.fill(
            Path(roundedRect: CGRect(
                x: x - flash.width / 2,
                y: y,
                width: flash.width,
                height: flash.length
            ), cornerRadius: flash.width / 2),
            with: flashShading
        )
        context.opacity = 1
    }

    // MARK: Transition helpers

    private func fadeLevel(at t: TimeInterval) -> Double {
        guard pendingState != nil else { return 1 }
        let elapsed = t - transitionStart
        if elapsed < Self.fadeHalfDuration {
            return max(0, 1 - elapsed / Self.fadeHalfDuration)
        }
        return min(1, (elapsed - Self.fadeHalfDuration) / Self.fadeHalfDuration)
    }

    // MARK: Deterministic seeding

    /// Stable across processes — unlike `Hashable`, which is seeded per launch.
    private static func salt(for state: ParticleState) -> UInt64 {
        switch state {
        case .clear: return 0xC1EA_0001
        case .cloudy: return 0xC10D_0002
        case .rain: return 0x0A1B_0003
        case .snow: return 0x50FF_0004
        case .thunderstorm: return 0x7845_0005
        }
    }

    private static func splitMix64(_ value: UInt64) -> UInt64 {
        var z = value &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Deterministic Double in [0, 1) for a seed and stream index.
    private static func unitRandom(_ seed: UInt64, stream: UInt64) -> Double {
        let mixed = splitMix64(seed ^ (stream &* 0xA24B_AED4_963E_E407))
        return Double(mixed >> 11) * (1.0 / 9_007_199_254_740_992.0) // 2^-53
    }

    private static func lerp(_ range: ClosedRange<Double>, _ t: Double) -> Double {
        range.lowerBound + (range.upperBound - range.lowerBound) * t
    }

    private static func zoneRect(_ zone: ParticleRecipe.SpawnZone, in size: CGSize) -> CGRect {
        switch zone {
        case .upperRightQuadrant:
            return CGRect(x: size.width / 2, y: 0, width: size.width / 2, height: size.height / 2)
        case .fullBleed, .topEdge:
            // topEdge spawns across the top and travels the full height via
            // the vertical wrap in `advance(to:in:)`.
            return CGRect(origin: .zero, size: size)
        }
    }
}
