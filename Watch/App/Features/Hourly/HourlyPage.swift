import Charts
import SwiftUI

struct HourlyPage: View {
    let weather: LocationWeather
    @Environment(PreferencesManager.self) private var preferences
    @State private var selectedHourIndex: Int?

    private let entitlementService = EntitlementService()

    private var visibleHours: [HourlyForecast] {
        let limit = entitlementService.isEntitled(.extendedHourly)
            ? Entitlements.premiumHourlyHours
            : Entitlements.freeHourlyHours
        return Array(weather.hourly.prefix(limit))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("Hourly")
                    .typeScale(.title)
                    .foregroundStyle(Palette.textPrimary)
                    .padding(.leading, Spacing.pageLeading)

                hourlyChart
                    .frame(height: 100)
                    .padding(.horizontal, Spacing.sm)
                    .accessibilityLabel(chartAccessibilitySummary)

                HairlineDivider()
                    .padding(.horizontal, Spacing.pageLeading)

                hourlyList
                    .padding(.leading, Spacing.pageLeading)

                if !entitlementService.isEntitled(.extendedHourly) {
                    premiumUpsell
                        .padding(.leading, Spacing.pageLeading)
                }
            }
        }
    }

    // MARK: - Chart

    private var hourlyChart: some View {
        Chart {
            ForEach(Array(visibleHours.prefix(12).enumerated()), id: \.element.id) { index, hour in
                BarMark(
                    x: .value("Hour", index),
                    y: .value("Precip", hour.precipitationProbability * 100)
                )
                .foregroundStyle(Palette.precipBlue.opacity(0.4))

                LineMark(
                    x: .value("Hour", index),
                    y: .value("Temp", convertedTemp(hour.temperatureCelsius))
                )
                .foregroundStyle(Palette.textPrimary)
                .interpolationMethod(.catmullRom)
            }

            if let selectedIndex = selectedHourIndex,
               selectedIndex < visibleHours.count {
                RuleMark(x: .value("Selected", selectedIndex))
                    .foregroundStyle(Palette.textTertiary)
                    .lineStyle(StrokeStyle(lineWidth: 0.5))
            }
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .stride(by: 3)) { value in
                if let index = value.as(Int.self), index < visibleHours.count {
                    AxisValueLabel {
                        Text(shortHourLabel(visibleHours[index].date))
                            .typeScale(.micro)
                            .foregroundStyle(Palette.textTertiary)
                    }
                }
            }
        }
    }

    // MARK: - Hourly List

    private var hourlyList: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(visibleHours) { hour in
                HourlyRow(hour: hour, temperatureUnit: preferences.temperatureUnit)
                if hour.id != visibleHours.last?.id {
                    HairlineDivider()
                }
            }
        }
    }

    // MARK: - Premium Upsell

    private var premiumUpsell: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HairlineDivider()
            Text("Unlock 48-hour forecast")
                .typeScale(.caption)
                .foregroundStyle(Palette.textSecondary)
            Text("Premium coming soon")
                .typeScale(.micro)
                .foregroundStyle(Palette.textTertiary)
        }
        .padding(.vertical, Spacing.sm)
    }

    // MARK: - Helpers

    private func convertedTemp(_ celsius: Double) -> Double {
        let measurement = Measurement(value: celsius, unit: UnitTemperature.celsius)
        return measurement.converted(to: preferences.temperatureUnit.unitTemperature).value
    }

    private func shortHourLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "ha"
        return formatter.string(from: date).lowercased()
    }

    private var chartAccessibilitySummary: String {
        guard let first = visibleHours.first, let last = visibleHours.last else {
            return "No hourly data available"
        }
        let tempUnit = preferences.temperatureUnit
        let lowTemp = visibleHours.map(\.temperatureCelsius).min() ?? 0
        let highTemp = visibleHours.map(\.temperatureCelsius).max() ?? 0
        let maxPrecip = visibleHours.map(\.precipitationProbability).max() ?? 0
        return "Hourly forecast from \(shortHourLabel(first.date)) to \(shortHourLabel(last.date)). Temperature ranges from \(UnitFormatter.shared.formatTemperature(lowTemp, unit: tempUnit)) to \(UnitFormatter.shared.formatTemperature(highTemp, unit: tempUnit)). Maximum precipitation probability \(Int(maxPrecip * 100)) percent."
    }
}

struct HourlyRow: View {
    let hour: HourlyForecast
    let temperatureUnit: TemperatureUnit
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: Spacing.sm) {
                    Text(hourLabel)
                        .typeScale(.caption)
                        .foregroundStyle(Palette.textSecondary)
                        .frame(width: 36, alignment: .leading)
                        .monospacedDigit()

                    WeatherIcon(symbolName: hour.condition.sfSymbol, size: .small)

                    Text(UnitFormatter.shared.formatTemperature(
                        hour.temperatureCelsius,
                        unit: temperatureUnit
                    ))
                    .typeScale(.body)
                    .monospacedDigit()
                    .foregroundStyle(Palette.textPrimary)

                    Spacer()

                    if hour.precipitationProbability > 0.05 {
                        HStack(spacing: 2) {
                            Image(systemName: "drop.fill")
                                .font(.system(size: 8))
                                .foregroundStyle(Palette.precipBlue)
                            Text("\(Int(hour.precipitationProbability * 100))%")
                                .typeScale(.micro)
                                .monospacedDigit()
                                .foregroundStyle(Palette.precipBlue)
                        }
                    }
                }
                .padding(.vertical, Spacing.sm)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(hourLabel), \(hour.condition.description), \(UnitFormatter.shared.formatTemperature(hour.temperatureCelsius, unit: temperatureUnit)), \(Int(hour.precipitationProbability * 100)) percent precipitation")

            if isExpanded {
                expandedDetail
            }
        }
    }

    private var expandedDetail: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            detailRow("Feels like", value: UnitFormatter.shared.formatTemperature(
                hour.feelsLikeCelsius, unit: temperatureUnit
            ))
            detailRow("Precipitation", value: String(format: "%.1f mm", hour.precipitationAmountMM))
            detailRow("Wind", value: UnitFormatter.shared.formatWindSpeed(
                hour.windSpeedMPS, unit: .system
            ))
            detailRow("Humidity", value: "\(Int(hour.humidity * 100))%")
        }
        .padding(.bottom, Spacing.sm)
        .padding(.leading, Spacing.xl)
    }

    private func detailRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .typeScale(.micro)
                .foregroundStyle(Palette.textTertiary)
            Spacer()
            Text(value)
                .typeScale(.micro)
                .monospacedDigit()
                .foregroundStyle(Palette.textSecondary)
        }
    }

    private var hourLabel: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "ha"
        return formatter.string(from: hour.date).lowercased()
    }
}
