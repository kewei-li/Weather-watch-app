import SwiftUI

struct OverviewPage: View {
    let location: SavedLocation
    let weather: LocationWeather
    var alerts: [WeatherAlert] = []
    @Environment(PreferencesManager.self) private var preferences

    var body: some View {
        ZStack(alignment: .topLeading) {
            // F10 atmosphere layer: always below text/data, decorative only.
            if preferences.weatherAnimationEnabled {
                ParticleEngineView(state: weather.current.condition.particleState)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    AlertBannerView(alerts: alerts)
                    locationHeader
                    temperatureDisplay
                    conditionText
                    highLowRow
                    HairlineDivider()
                    miniHourlyStrip
                }
                .padding(.leading, Spacing.pageLeading)
                .padding(.trailing, Spacing.sm)
            }
        }
    }

    private var locationHeader: some View {
        Text(location.displayName)
            .typeScale(.caption)
            .foregroundStyle(Palette.textSecondary)
            .monospacedDigit()
    }

    private var temperatureDisplay: some View {
        Text(UnitFormatter.shared.formatTemperature(
            weather.current.temperatureCelsius,
            unit: preferences.temperatureUnit
        ))
        .typeScale(.largeTitle)
        .monospacedDigit()
        .foregroundStyle(Palette.textPrimary)
        .accessibilityLabel("Current temperature \(UnitFormatter.shared.formatTemperature(weather.current.temperatureCelsius, unit: preferences.temperatureUnit))")
    }

    private var conditionText: some View {
        Text(weather.current.condition.description)
            .typeScale(.body)
            .foregroundStyle(Palette.textPrimary)
    }

    private var highLowRow: some View {
        HStack(spacing: Spacing.sm) {
            Text("H:\(UnitFormatter.shared.formatTemperature(weather.current.highTemperatureCelsius, unit: preferences.temperatureUnit))")
                .monospacedDigit()
            Text("L:\(UnitFormatter.shared.formatTemperature(weather.current.lowTemperatureCelsius, unit: preferences.temperatureUnit))")
                .monospacedDigit()
        }
        .typeScale(.caption)
        .foregroundStyle(Palette.textSecondary)
        .accessibilityElement(children: .combine)
    }

    private var miniHourlyStrip: some View {
        let upcoming = Array(weather.hourly.prefix(6))
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.md) {
                ForEach(upcoming) { hour in
                    VStack(spacing: Spacing.xs) {
                        Text(hourLabel(hour.date))
                            .typeScale(.micro)
                            .foregroundStyle(Palette.textTertiary)
                        WeatherIcon(symbolName: hour.condition.sfSymbol, size: .small)
                        Text(UnitFormatter.shared.formatTemperature(
                            hour.temperatureCelsius,
                            unit: preferences.temperatureUnit
                        ))
                        .typeScale(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Palette.textPrimary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func hourLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "ha"
        return formatter.string(from: date).lowercased()
    }
}
