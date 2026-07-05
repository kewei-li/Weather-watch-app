import Foundation
import SwiftData
import SwiftUI

@MainActor
@Observable
final class PreferencesManager {
    private(set) var preferences: UserPreferences

    var temperatureUnit: TemperatureUnit {
        get { preferences.temperatureUnit }
        set { preferences.temperatureUnit = newValue }
    }

    var windSpeedUnit: WindSpeedUnit {
        get { preferences.windSpeedUnit }
        set { preferences.windSpeedUnit = newValue }
    }

    var theme: AppTheme {
        get { preferences.theme }
        set { preferences.theme = newValue }
    }

    var onboardingCompleted: Bool {
        get { preferences.onboardingCompleted }
        set {
            preferences.onboardingCompleted = newValue
            preferences.updatedAt = Date()
        }
    }

    var weatherAnimationEnabled: Bool {
        get { preferences.weatherAnimationEnabled }
        set {
            preferences.weatherAnimationEnabled = newValue
            preferences.updatedAt = Date()
        }
    }

    var lastViewedLocationId: UUID? {
        get { preferences.lastViewedLocationId }
        set {
            preferences.lastViewedLocationId = newValue
            preferences.updatedAt = Date()
        }
    }

    init(context: ModelContext) {
        let descriptor = FetchDescriptor<UserPreferences>()
        if let existing = try? context.fetch(descriptor).first {
            self.preferences = existing
        } else {
            let prefs = UserPreferences()
            context.insert(prefs)
            try? context.save()
            self.preferences = prefs
        }
    }
}
