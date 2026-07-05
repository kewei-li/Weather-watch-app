import Testing
@testable import Watch

@Suite("ParticleRecipe Tests (F10)")
struct ParticleRecipeTests {
    static let allStates: [ParticleState] = [.clear, .cloudy, .rain, .snow, .thunderstorm]

    // MARK: - Hard caps (PRD §5.2)

    @Test(
        "Total particle count including flash never exceeds the hard cap of 12",
        arguments: ParticleRecipeTests.allStates
    )
    func totalCountWithinHardCap(state: ParticleState) {
        let recipe = ParticleRecipe.recipe(for: state)
        #expect(ParticleRecipe.maxOnScreenParticles == 12)
        #expect(recipe.totalParticleCount <= 12)
        #expect(recipe.totalParticleCount <= ParticleRecipe.maxOnScreenParticles)
    }

    @Test(
        "Non-flash opacity upper bound is at most 0.3",
        arguments: ParticleRecipeTests.allStates
    )
    func opacityWithinCap(state: ParticleState) {
        let recipe = ParticleRecipe.recipe(for: state)
        #expect(recipe.opacityRange.upperBound <= 0.3)
        #expect(recipe.opacityRange.lowerBound >= 0)
        #expect(recipe.opacityRange.lowerBound <= recipe.opacityRange.upperBound)
    }

    // MARK: - Per-state counts (PRD §6.11 recipe table)

    @Test("recipe(for:) returns the PRD particle counts")
    func recipeCounts() {
        #expect(ParticleRecipe.recipe(for: .clear).particleCount == 5)
        #expect(ParticleRecipe.recipe(for: .cloudy).particleCount == 4)
        #expect(ParticleRecipe.recipe(for: .rain).particleCount == 10)
        #expect(ParticleRecipe.recipe(for: .snow).particleCount == 8)

        let thunderstorm = ParticleRecipe.recipe(for: .thunderstorm)
        #expect(thunderstorm.particleCount == 10)
        #expect(thunderstorm.flashOverlay != nil)
        #expect(thunderstorm.totalParticleCount == 11)
    }

    @Test(
        "Only thunderstorm carries a flash overlay",
        arguments: ParticleRecipeTests.allStates
    )
    func flashOnlyOnThunderstorm(state: ParticleState) {
        let recipe = ParticleRecipe.recipe(for: state)
        if state == .thunderstorm {
            #expect(recipe.flashOverlay != nil)
        } else {
            #expect(recipe.flashOverlay == nil)
        }
    }

    // MARK: - Flash constraints (WCAG 2.3.1 / PRD §6.11 detail 7)

    @Test("Flash spec obeys lifetime, peak opacity and interval limits")
    func flashSpecLimits() throws {
        let flash = try #require(ParticleRecipe.recipe(for: .thunderstorm).flashOverlay)
        #expect(flash.peakOpacity <= 0.8)
        #expect(flash.lifetime <= 0.150)
        #expect(flash.intervalRange.lowerBound >= 4)
        #expect(flash.intervalRange.upperBound <= 6)
        #expect(flash.colorToken == .flash)
    }

    // MARK: - Shapes and spawn zones (PRD §6.11 recipe table)

    @Test("Shapes match the PRD recipe table")
    func shapes() {
        #expect(ParticleRecipe.recipe(for: .clear).shape == .dot(sizeRange: 1.5...2.5))
        #expect(ParticleRecipe.recipe(for: .cloudy).shape == .disc(sizeRange: 28...46))
        #expect(ParticleRecipe.recipe(for: .rain).shape == .dash(width: 1.5, length: 9))
        #expect(ParticleRecipe.recipe(for: .snow).shape == .dot(sizeRange: 1.5...3))
        #expect(ParticleRecipe.recipe(for: .thunderstorm).shape == .dash(width: 1.5, length: 9))
    }

    @Test("Spawn zones match the PRD recipe table")
    func spawnZones() {
        #expect(ParticleRecipe.recipe(for: .clear).spawnZone == .upperRightQuadrant)
        #expect(ParticleRecipe.recipe(for: .cloudy).spawnZone == .fullBleed)
        #expect(ParticleRecipe.recipe(for: .rain).spawnZone == .topEdge)
        #expect(ParticleRecipe.recipe(for: .snow).spawnZone == .topEdge)
        #expect(ParticleRecipe.recipe(for: .thunderstorm).spawnZone == .topEdge)
    }

    // MARK: - Color tokens

    @Test("Every color token maps to a Palette particle token")
    func colorTokens() {
        // ParticleColorToken is exhaustive over the five Palette particle
        // tokens; calling color() for every case proves the mapping is total
        // (each case returns a Palette-backed Color — compiling is the proof
        // that no literal colors are involved).
        #expect(ParticleColorToken.allCases.count == 5)
        for token in ParticleColorToken.allCases {
            _ = token.color()
        }

        #expect(ParticleRecipe.recipe(for: .clear).colorToken == .sunWarm)
        #expect(ParticleRecipe.recipe(for: .cloudy).colorToken == .cloudGray)
        #expect(ParticleRecipe.recipe(for: .rain).colorToken == .rainBlue)
        #expect(ParticleRecipe.recipe(for: .snow).colorToken == .snow)
        #expect(ParticleRecipe.recipe(for: .thunderstorm).colorToken == .rainBlue)
        #expect(ParticleRecipe.recipe(for: .thunderstorm).flashOverlay?.colorToken == .flash)
    }

    // MARK: - Motion character (behavioral guards on the recipe data)

    @Test("Thunderstorm base motion equals the rain recipe")
    func thunderstormReusesRain() {
        let rain = ParticleRecipe.recipe(for: .rain)
        let storm = ParticleRecipe.recipe(for: .thunderstorm)
        #expect(storm.shape == rain.shape)
        #expect(storm.opacityRange == rain.opacityRange)
        #expect(storm.fallSpeedRange == rain.fallSpeedRange)
        #expect(storm.horizontalDrift == rain.horizontalDrift)
        #expect(storm.spawnZone == rain.spawnZone)
        #expect(storm.colorToken == rain.colorToken)
        #expect(storm.particleCount == rain.particleCount)
    }

    @Test("Motion parameters express the PRD character per state")
    func motionCharacter() {
        let clear = ParticleRecipe.recipe(for: .clear)
        #expect(clear.upwardFloat)
        #expect(clear.breathingPeriod == 2)
        #expect(clear.swayAmplitude > 0)
        #expect(clear.opacityRange == 0.12...0.25)

        let cloudy = ParticleRecipe.recipe(for: .cloudy)
        #expect(cloudy.horizontalDrift != 0)
        #expect(cloudy.fallSpeedRange == 0...0)
        #expect(!cloudy.upwardFloat)
        #expect(cloudy.opacityRange == 0.05...0.08)

        let rain = ParticleRecipe.recipe(for: .rain)
        let snow = ParticleRecipe.recipe(for: .snow)
        // Rain falls fast with a slight wind angle; snow falls slowly and sways.
        #expect(rain.fallSpeedRange.lowerBound > snow.fallSpeedRange.upperBound)
        #expect(rain.horizontalDrift != 0)
        #expect(rain.opacityRange == 0.22...0.30)
        #expect(snow.swayAmplitude > 0)
        #expect(snow.opacityRange.lowerBound == 0.25)
        #expect(!rain.upwardFloat)
        #expect(!snow.upwardFloat)
    }
}
