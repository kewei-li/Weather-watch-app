import SwiftUI

struct SettingsView: View {
    @Environment(PreferencesManager.self) private var preferences

    var body: some View {
        List {
            Section {
                temperaturePicker
                windSpeedPicker
            } header: {
                Text("Units")
            }

            Section {
                themePicker
                animationToggle
            } header: {
                Text("Appearance")
            }

            Section {
                severeAlertsToggle
                generalAlertsToggle
                lightningAlertsToggle
                lightningRadiusStepper
                allClearToggle
            } header: {
                Text("Alerts")
            }

            Section {
                aboutRow
            }
        }
        .navigationTitle("Settings")
    }

    private var temperaturePicker: some View {
        Picker("Temperature", selection: Bindable(preferences).temperatureUnit) {
            Text("System").tag(TemperatureUnit.system)
            Text("\u{00B0}F").tag(TemperatureUnit.fahrenheit)
            Text("\u{00B0}C").tag(TemperatureUnit.celsius)
        }
        .accessibilityLabel("Temperature unit")
        .accessibilityValue(temperatureUnitLabel)
    }

    private var windSpeedPicker: some View {
        Picker("Wind Speed", selection: Bindable(preferences).windSpeedUnit) {
            Text("System").tag(WindSpeedUnit.system)
            Text("mph").tag(WindSpeedUnit.mph)
            Text("km/h").tag(WindSpeedUnit.kmh)
        }
        .accessibilityLabel("Wind speed unit")
        .accessibilityValue(windSpeedUnitLabel)
    }

    private var themePicker: some View {
        Picker("Theme", selection: Bindable(preferences).theme) {
            Text("Dark").tag(AppTheme.dark)
            Text("Light").tag(AppTheme.light)
            Text("Auto").tag(AppTheme.auto)
        }
        .accessibilityLabel("Appearance theme")
        .accessibilityValue(themeLabel)
    }

    private var animationToggle: some View {
        Toggle("Weather effects", isOn: Bindable(preferences).weatherAnimationEnabled)
            .accessibilityLabel("Weather animation effects")
            .accessibilityValue(preferences.weatherAnimationEnabled ? "On" : "Off")
    }

    private var severeAlertsToggle: some View {
        Toggle("Severe weather alerts", isOn: alertPreferenceBinding(\.nwsSevereAlertsEnabled))
            .accessibilityLabel("Severe weather alerts")
            .accessibilityValue(preferences.preferences.nwsSevereAlertsEnabled ? "On" : "Off")
    }

    private var generalAlertsToggle: some View {
        Toggle("General weather alerts", isOn: alertPreferenceBinding(\.nwsGeneralAlertsEnabled))
            .accessibilityLabel("General weather alerts")
            .accessibilityValue(preferences.preferences.nwsGeneralAlertsEnabled ? "On" : "Off")
    }

    private var lightningAlertsToggle: some View {
        Toggle("Lightning alerts", isOn: alertPreferenceBinding(\.lightningAlertsEnabled))
            .accessibilityLabel("Lightning alerts")
            .accessibilityValue(preferences.preferences.lightningAlertsEnabled ? "On" : "Off")
    }

    private var allClearToggle: some View {
        Toggle("All-clear notifications", isOn: alertPreferenceBinding(\.allClearNotificationsEnabled))
            .accessibilityLabel("All-clear notifications")
            .accessibilityValue(preferences.preferences.allClearNotificationsEnabled ? "On" : "Off")
    }

    private func alertPreferenceBinding(
        _ keyPath: ReferenceWritableKeyPath<UserPreferences, Bool>
    ) -> Binding<Bool> {
        Binding(
            get: { preferences.preferences[keyPath: keyPath] },
            set: {
                preferences.preferences[keyPath: keyPath] = $0
                preferences.preferences.updatedAt = Date()
            }
        )
    }

    private var lightningRadiusStepper: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Lightning radius")
                .typeScale(.body)
                .foregroundStyle(Palette.textPrimary)
            Text("\(preferences.preferences.lightningRadiusMiles) miles")
                .typeScale(.caption)
                .monospacedDigit()
                .foregroundStyle(Palette.textSecondary)
            Stepper(
                value: Binding(
                    get: { preferences.preferences.lightningRadiusMiles },
                    set: {
                        preferences.preferences.lightningRadiusMiles = $0
                        preferences.preferences.updatedAt = Date()
                    }
                ),
                in: 5...30,
                step: 5
            ) {
                EmptyView()
            }
            .accessibilityLabel("Lightning alert radius")
            .accessibilityValue("\(preferences.preferences.lightningRadiusMiles) miles")
        }
    }

    private var aboutRow: some View {
        NavigationLink {
            AboutView()
        } label: {
            Text("About")
                .typeScale(.body)
                .foregroundStyle(Palette.textPrimary)
        }
    }

    // MARK: - Accessibility Labels

    private var temperatureUnitLabel: String {
        switch preferences.temperatureUnit {
        case .system: return "System default"
        case .fahrenheit: return "Fahrenheit"
        case .celsius: return "Celsius"
        }
    }

    private var windSpeedUnitLabel: String {
        switch preferences.windSpeedUnit {
        case .system: return "System default"
        case .mph: return "Miles per hour"
        case .kmh: return "Kilometers per hour"
        }
    }

    private var themeLabel: String {
        switch preferences.theme {
        case .dark: return "Dark"
        case .light: return "Light"
        case .auto: return "Automatic"
        }
    }
}

struct AboutView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("Weather")
                .typeScale(.title)
                .foregroundStyle(Palette.textPrimary)

            Text("Version 1.0")
                .typeScale(.caption)
                .foregroundStyle(Palette.textSecondary)

            Text("Data provided by Apple WeatherKit and the National Weather Service.")
                .typeScale(.caption)
                .foregroundStyle(Palette.textTertiary)
        }
        .padding(.leading, Spacing.pageLeading)
        .navigationTitle("About")
    }
}
