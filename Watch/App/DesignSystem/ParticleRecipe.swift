import SwiftUI

// F10 unified particle engine — recipe data (PRD §5.2 / §6.11).
//
// This file is PURE DATA. It contains no rendering logic. All five weather
// states are expressed exclusively as `ParticleRecipe` values; the engine
// (`ParticleEngine.swift`) knows nothing about individual weather states.
// Numeric tuning happens here and only here (CLAUDE.md motion rules).

// MARK: - ParticleColorToken

/// Semantic color tokens for particles. Maps ONLY to `Palette` particle
/// tokens so recipes never carry literal color values and follow the
/// dark/light theme mapping automatically (PRD §6.11 detail 6).
enum ParticleColorToken: CaseIterable, Sendable {
    case sunWarm
    case cloudGray
    case rainBlue
    case snow
    case flash

    func color() -> Color {
        switch self {
        case .sunWarm: return Palette.particleSunWarm
        case .cloudGray: return Palette.particleCloudGray
        case .rainBlue: return Palette.particleRainBlue
        case .snow: return Palette.particleSnow
        case .flash: return Palette.particleFlash
        }
    }
}

// MARK: - FlashSpec

/// Lightning flash overlay for the thunderstorm recipe. Constraints follow
/// WCAG 2.3.1 and PRD §6.11 detail 7: one tiny flash particle, at most one
/// flash every 4-6 seconds, lifetime ≤ 150 ms, peak opacity ≤ 0.8.
struct FlashSpec: Sendable, Equatable {
    /// Seconds between consecutive flashes. Must stay within 4...6.
    let intervalRange: ClosedRange<Double>
    /// Seconds a single flash is visible. Must be ≤ 0.150.
    let lifetime: Double
    /// Peak opacity at the middle of the flash envelope. Must be ≤ 0.8.
    let peakOpacity: Double
    /// Width of the bright vertical dash, in points (tiny area).
    let width: Double
    /// Length of the bright vertical dash, in points (tiny area).
    let length: Double
    /// Always `.flash`; kept explicit so the recipe stays self-describing.
    let colorToken: ParticleColorToken
}

// MARK: - ParticleRecipe

/// One weather state's complete particle configuration (PRD §6.11 table).
/// Adding a weather state means adding a recipe — never engine code.
struct ParticleRecipe: Sendable, Equatable {
    enum Shape: Sendable, Equatable {
        /// Small round point; diameter seeded per particle within `sizeRange` (pt).
        case dot(sizeRange: ClosedRange<Double>)
        /// Large low-opacity circle ("a disc is a cloud"); diameter within `sizeRange` (pt).
        case disc(sizeRange: ClosedRange<Double>)
        /// Short line drawn along the particle's velocity vector (pt).
        case dash(width: Double, length: Double)
        /// Bright vertical dash used by the flash overlay (pt).
        case flash(width: Double, length: Double)
    }

    enum SpawnZone: Sendable, Equatable {
        /// Particles live in the upper-right quadrant ("light dust is clear sky").
        case upperRightQuadrant
        /// Particles are distributed across the whole canvas.
        case fullBleed
        /// Particles spawn across the top and travel downward, respawning at the top.
        case topEdge
    }

    /// Hard cap on simultaneously drawn particles, INCLUDING effect particles
    /// such as the lightning flash (PRD §5.2 rule 2).
    static let maxOnScreenParticles = 12

    let particleCount: Int
    let shape: Shape
    /// Per-particle opacity range. Non-flash particles must stay ≤ 0.3 (PRD §5.2).
    let opacityRange: ClosedRange<Double>

    // MARK: Motion parameters

    /// Vertical speed range in pt/s. With `upwardFloat` the same magnitudes
    /// move particles upward instead of downward. `0...0` means no vertical motion.
    let fallSpeedRange: ClosedRange<Double>
    /// Constant horizontal velocity in pt/s (wind); particles wrap at the edges.
    let horizontalDrift: Double
    /// Sine sway amplitude in pt (0 = no sway).
    let swayAmplitude: Double
    /// Sine sway frequency in Hz.
    let swayFrequency: Double
    /// Opacity breathing period in seconds (0 = constant per-particle opacity).
    let breathingPeriod: Double
    /// When true, particles float upward instead of falling.
    let upwardFloat: Bool

    let spawnZone: SpawnZone
    let colorToken: ParticleColorToken
    /// Present only on the thunderstorm recipe.
    let flashOverlay: FlashSpec?

    /// Total drawn particles including the flash overlay particle.
    var totalParticleCount: Int {
        particleCount + (flashOverlay == nil ? 0 : 1)
    }

    // MARK: - The five recipes (PRD §6.11 baseline table)

    /// Clear: 5 warm dots concentrated in the upper-right quadrant, slowly
    /// floating upward with a slight sway and a 2 s opacity breathing cycle.
    static let clear = ParticleRecipe(
        particleCount: 5,
        shape: .dot(sizeRange: 1.5...2.5),
        opacityRange: 0.12...0.25,
        fallSpeedRange: 3...6,
        horizontalDrift: 0,
        swayAmplitude: 2,
        swayFrequency: 0.25,
        breathingPeriod: 2,
        upwardFloat: true,
        spawnZone: .upperRightQuadrant,
        colorToken: .sunWarm,
        flashOverlay: nil
    )

    /// Cloudy: 4 large, very low-opacity discs drifting horizontally and
    /// wrapping around at the edges. The disc IS the cloud — no cloud outlines.
    static let cloudy = ParticleRecipe(
        particleCount: 4,
        shape: .disc(sizeRange: 28...46),
        opacityRange: 0.05...0.08,
        fallSpeedRange: 0...0,
        horizontalDrift: 3,
        swayAmplitude: 0,
        swayFrequency: 0,
        breathingPeriod: 0,
        upwardFloat: false,
        spawnZone: .fullBleed,
        colorToken: .cloudGray,
        flashOverlay: nil
    )

    /// Rain: 10 short dashes drawn along the velocity vector, falling fast
    /// with a slight wind angle, respawning at the top edge.
    static let rain = ParticleRecipe(
        particleCount: 10,
        shape: .dash(width: 1.5, length: 9),
        opacityRange: 0.22...0.30,
        fallSpeedRange: 110...160,
        horizontalDrift: 14,
        swayAmplitude: 0,
        swayFrequency: 0,
        breathingPeriod: 0,
        upwardFloat: false,
        spawnZone: .topEdge,
        colorToken: .rainBlue,
        flashOverlay: nil
    )

    /// Snow: 8 dots falling slowly with a sine sway, respawning at the top edge.
    /// Note: the PRD table baseline lists opacity 0.25-0.32, but §6.11 forbids
    /// exceeding the §5.2 caps (opacity ≤ 0.3), so the upper bound is clamped
    /// to 0.30 here.
    static let snow = ParticleRecipe(
        particleCount: 8,
        shape: .dot(sizeRange: 1.5...3),
        opacityRange: 0.25...0.30,
        fallSpeedRange: 12...20,
        horizontalDrift: 0,
        swayAmplitude: 6,
        swayFrequency: 0.35,
        breathingPeriod: 0,
        upwardFloat: false,
        spawnZone: .topEdge,
        colorToken: .snow,
        flashOverlay: nil
    )

    /// Thunderstorm: the rain recipe plus ONE flash particle — a bright
    /// vertical dash with lifetime ≤ 150 ms firing once every 4-6 s at peak
    /// opacity ≤ 0.8 over a tiny area. Total particles: 10 + 1 = 11 (cap 12).
    static let thunderstorm = ParticleRecipe(
        particleCount: 10,
        shape: .dash(width: 1.5, length: 9),
        opacityRange: 0.22...0.30,
        fallSpeedRange: 110...160,
        horizontalDrift: 14,
        swayAmplitude: 0,
        swayFrequency: 0,
        breathingPeriod: 0,
        upwardFloat: false,
        spawnZone: .topEdge,
        colorToken: .rainBlue,
        flashOverlay: FlashSpec(
            intervalRange: 4...6,
            lifetime: 0.150,
            peakOpacity: 0.8,
            width: 2,
            length: 22,
            colorToken: .flash
        )
    )

    // MARK: - State mapping

    static func recipe(for state: ParticleState) -> ParticleRecipe {
        switch state {
        case .clear: return .clear
        case .cloudy: return .cloudy
        case .rain: return .rain
        case .snow: return .snow
        case .thunderstorm: return .thunderstorm
        }
    }
}
