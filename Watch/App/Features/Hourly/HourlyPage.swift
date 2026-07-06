import Accessibility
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
                    .accessibilityChartDescriptor(chartDescriptor)

                HairlineDivider()
                    .padding(.horizontal, Spacing.pageLeading)

                hourlyList
                    .padding(.leading, Spacing.pageLeading)

                if !entitlementService.isEntitled(.extendedHourly) {
                    premiumUpsell
                        .padding(.leading, Spacing.pageLeading)
                }

                DataTimestampFooter(weather.current.fetchedAt)
                    .padding(.leading, Spacing.pageLeading)
                    .padding(.top, Spacing.xs)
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
        DateFormatting.hour(date)
    }

    // Audio Graph descriptor (a11y P1): exposes the same 12 hours the chart plots
    // so VoiceOver can render an audible temperature curve with per-point
    // precipitation. Labels are pre-formatted here on the main actor so the
    // descriptor itself carries only Sendable value data.
    private var chartDescriptor: HourlyChartAXDescriptor {
        let hours = Array(visibleHours.prefix(12))
        return HourlyChartAXDescriptor(
            temperatures: hours.map { convertedTemp($0.temperatureCelsius) },
            precipProbabilities: hours.map { $0.precipitationProbability * 100 },
            hourLabels: hours.map { shortHourLabel($0.date) },
            summary: chartAccessibilitySummary
        )
    }

    private var chartAccessibilitySummary: String {
        guard let first = visibleHours.first, let last = visibleHours.last else {
            return String(localized: "No hourly data available")
        }
        let tempUnit = preferences.temperatureUnit
        let lowTemp = visibleHours.map(\.temperatureCelsius).min() ?? 0
        let highTemp = visibleHours.map(\.temperatureCelsius).max() ?? 0
        let maxPrecip = visibleHours.map(\.precipitationProbability).max() ?? 0
        return String(localized: "Hourly forecast from \(shortHourLabel(first.date)) to \(shortHourLabel(last.date)). Temperature ranges from \(UnitFormatter.shared.formatTemperature(lowTemp, unit: tempUnit)) to \(UnitFormatter.shared.formatTemperature(highTemp, unit: tempUnit)). Maximum precipitation probability \(Int(maxPrecip * 100)) percent.")
    }
}

struct HourlyRow: View {
    let hour: HourlyForecast
    let temperatureUnit: TemperatureUnit
    @State private var isExpanded = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var dropIconSize: CGFloat = 8
    @ScaledMetric(relativeTo: .caption) private var chevronSize: CGFloat = 9

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                // At accessibility Dynamic Type sizes (AX1-AX5) the fixed-width time
                // column and single-line HStack clip the scaled text; reflow
                // vertically instead so nothing truncates (PRD §5.3 rule 2 /
                // WCAG 1.4.10).
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        accessibilityRow
                    } else {
                        compactRow
                    }
                }
                .padding(.vertical, Spacing.sm)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(String(localized: "\(hourLabel), \(hour.condition.description), \(UnitFormatter.shared.formatTemperature(hour.temperatureCelsius, unit: temperatureUnit)), \(Int(hour.precipitationProbability * 100)) percent precipitation"))

            if isExpanded {
                expandedDetail
            }
        }
    }

    private var compactRow: some View {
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
                precipBadge
            }

            // Subtle expand affordance: signals the row opens to reveal
            // feels-like / precip / wind. Rotates to point up when expanded
            // (animated alongside the isExpanded toggle). The row's combined
            // a11y element already exposes the button, so hide this from VoiceOver.
            Image(systemName: "chevron.down")
                .font(.system(size: chevronSize, weight: .medium))
                .foregroundStyle(Palette.textTertiary)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                .accessibilityHidden(true)
        }
    }

    // Stacked layout for accessibility sizes: time + icon on one line, temperature
    // and precipitation below — no fixed column widths, so text wraps rather than
    // truncating.
    private var accessibilityRow: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.sm) {
                Text(hourLabel)
                    .typeScale(.caption)
                    .foregroundStyle(Palette.textSecondary)
                    .monospacedDigit()

                WeatherIcon(symbolName: hour.condition.sfSymbol, size: .small)
            }

            HStack(spacing: Spacing.sm) {
                Text(UnitFormatter.shared.formatTemperature(
                    hour.temperatureCelsius,
                    unit: temperatureUnit
                ))
                .typeScale(.body)
                .monospacedDigit()
                .foregroundStyle(Palette.textPrimary)

                if hour.precipitationProbability > 0.05 {
                    precipBadge
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var precipBadge: some View {
        HStack(spacing: 2) {
            Image(systemName: "drop.fill")
                .font(.system(size: dropIconSize))
                .foregroundStyle(Palette.precipBlue)
            Text("\(Int(hour.precipitationProbability * 100))%")
                .typeScale(.micro)
                .monospacedDigit()
                .foregroundStyle(Palette.precipBlue)
        }
    }

    private var expandedDetail: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            detailRow(String(localized: "Feels like"), value: UnitFormatter.shared.formatTemperature(
                hour.feelsLikeCelsius, unit: temperatureUnit
            ))
            detailRow(String(localized: "Precipitation"), value: String(format: "%.1f mm", hour.precipitationAmountMM))
            detailRow(String(localized: "Wind"), value: UnitFormatter.shared.formatWindSpeed(
                hour.windSpeedMPS, unit: .system
            ))
            detailRow(String(localized: "Humidity"), value: "\(Int(hour.humidity * 100))%")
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
        DateFormatting.hour(hour.date)
    }
}

// MARK: - Audio Graph

/// Builds an `AXChartDescriptor` for the hourly combo chart so VoiceOver's Audio
/// Graph can play the temperature curve (primary Y axis) with per-hour
/// precipitation (a second series). All inputs are pre-formatted Sendable value
/// data, so the descriptor never touches main-actor-isolated formatting.
struct HourlyChartAXDescriptor: AXChartDescriptorRepresentable {
    /// Temperatures in the user's display unit, one per plotted hour.
    let temperatures: [Double]
    /// Precipitation probabilities as percentages (0–100), one per plotted hour.
    let precipProbabilities: [Double]
    /// Pre-formatted hour labels (e.g. "9pm"), one per plotted hour.
    let hourLabels: [String]
    /// Text summary reused from the chart's accessibility label.
    let summary: String

    func makeChartDescriptor() -> AXChartDescriptor {
        let labels = hourLabels
        let count = temperatures.count

        let xAxis = AXNumericDataAxisDescriptor(
            title: "Time",
            range: 0...Double(max(count - 1, 0)),
            gridlinePositions: []
        ) { value in
            let index = Int(value.rounded())
            guard index >= 0, index < labels.count else { return "" }
            return labels[index]
        }

        let minTemp = temperatures.min() ?? 0
        let maxTemp = temperatures.max() ?? 0
        let tempAxis = AXNumericDataAxisDescriptor(
            title: "Temperature",
            range: minTemp...(maxTemp > minTemp ? maxTemp : minTemp + 1),
            gridlinePositions: []
        ) { value in
            "\(Int(value.rounded()))°"
        }

        let precipAxis = AXNumericDataAxisDescriptor(
            title: "Precipitation probability",
            range: 0...100,
            gridlinePositions: []
        ) { value in
            "\(Int(value.rounded())) percent"
        }

        let temperatureSeries = AXDataSeriesDescriptor(
            name: "Temperature",
            isContinuous: true,
            dataPoints: temperatures.indices.map { index in
                AXDataPoint(
                    x: Double(index),
                    y: temperatures[index],
                    label: index < labels.count ? labels[index] : nil
                )
            }
        )

        let precipitationSeries = AXDataSeriesDescriptor(
            name: "Precipitation probability",
            isContinuous: false,
            dataPoints: precipProbabilities.indices.map { index in
                AXDataPoint(
                    x: Double(index),
                    y: precipProbabilities[index],
                    label: index < labels.count ? labels[index] : nil
                )
            }
        )

        return AXChartDescriptor(
            title: "Hourly forecast",
            summary: summary,
            xAxis: xAxis,
            yAxis: tempAxis,
            additionalAxes: [precipAxis],
            series: [temperatureSeries, precipitationSeries]
        )
    }
}
