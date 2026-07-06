import SwiftUI

struct DayDetailView: View {
    let day: DailyForecast
    @Environment(PreferencesManager.self) private var preferences

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                Text(dayLabel)
                    .typeScale(.title)
                    .foregroundStyle(Palette.textPrimary)

                daySection
                HairlineDivider()
                nightSection
            }
            .padding(.leading, Spacing.pageLeading)
            .padding(.trailing, Spacing.sm)
        }
        .navigationTitle(dayLabel)
    }

    private var daySection: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Day")
                .typeScale(.caption)
                .foregroundStyle(Palette.textTertiary)

            HStack(spacing: Spacing.sm) {
                WeatherIcon(symbolName: day.dayCondition.sfSymbol, size: .large)
                Text(day.dayCondition.description)
                    .typeScale(.body)
                    .foregroundStyle(Palette.textPrimary)
            }

            detailRow(String(localized: "High"), value: UnitFormatter.shared.formatTemperature(
                day.highTemperatureCelsius, unit: preferences.temperatureUnit
            ))
            detailRow(String(localized: "Precipitation"), value: "\(Int(day.dayPrecipProbability * 100))%")
            detailRow(String(localized: "Wind"), value: UnitFormatter.shared.formatWindSpeed(
                day.dayWindSpeedMPS, unit: preferences.windSpeedUnit
            ))
        }
    }

    private var nightSection: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Night")
                .typeScale(.caption)
                .foregroundStyle(Palette.textTertiary)

            HStack(spacing: Spacing.sm) {
                WeatherIcon(symbolName: day.nightCondition.nightSFSymbol, size: .large)
                Text(day.nightCondition.description)
                    .typeScale(.body)
                    .foregroundStyle(Palette.textPrimary)
            }

            detailRow(String(localized: "Low"), value: UnitFormatter.shared.formatTemperature(
                day.lowTemperatureCelsius, unit: preferences.temperatureUnit
            ))
            detailRow(String(localized: "Precipitation"), value: "\(Int(day.nightPrecipProbability * 100))%")
            detailRow(String(localized: "Wind"), value: UnitFormatter.shared.formatWindSpeed(
                day.nightWindSpeedMPS, unit: preferences.windSpeedUnit
            ))
        }
    }

    private func detailRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .typeScale(.caption)
                .foregroundStyle(Palette.textSecondary)
            Spacer()
            Text(value)
                .typeScale(.caption)
                .monospacedDigit()
                .foregroundStyle(Palette.textPrimary)
        }
    }

    private var dayLabel: String {
        DateFormatting.longDay(day.date)
    }
}
