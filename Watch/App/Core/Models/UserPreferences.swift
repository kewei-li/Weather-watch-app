import Foundation
import SwiftData

@Model
final class UserPreferences {
    @Attribute(.unique) var id: String
    var temperatureUnitRaw: String
    var windSpeedUnitRaw: String
    var themeRaw: String
    var lightningRadiusMiles: Int
    var onboardingCompleted: Bool
    var onboardingStep: Int
    var lastViewedLocationId: UUID?
    var weatherAnimationEnabled: Bool
    var showCurrentLocation: Bool
    var updatedAt: Date

    var temperatureUnit: TemperatureUnit {
        get { TemperatureUnit(rawValue: temperatureUnitRaw) ?? .system }
        set { temperatureUnitRaw = newValue.rawValue; updatedAt = Date() }
    }

    var windSpeedUnit: WindSpeedUnit {
        get { WindSpeedUnit(rawValue: windSpeedUnitRaw) ?? .system }
        set { windSpeedUnitRaw = newValue.rawValue; updatedAt = Date() }
    }

    var theme: AppTheme {
        get { AppTheme(rawValue: themeRaw) ?? .dark }
        set { themeRaw = newValue.rawValue; updatedAt = Date() }
    }

    init() {
        self.id = "default"
        self.temperatureUnitRaw = TemperatureUnit.system.rawValue
        self.windSpeedUnitRaw = WindSpeedUnit.system.rawValue
        self.themeRaw = AppTheme.dark.rawValue
        self.lightningRadiusMiles = 20
        self.onboardingCompleted = false
        self.onboardingStep = 0
        self.lastViewedLocationId = nil
        self.weatherAnimationEnabled = true
        self.showCurrentLocation = true
        self.updatedAt = Date()
    }
}
