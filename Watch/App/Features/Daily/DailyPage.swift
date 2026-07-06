import SwiftUI

struct DailyPage: View {
    let weather: LocationWeather
    @Environment(PreferencesManager.self) private var preferences

    private var globalMin: Double {
        weather.daily.map(\.lowTemperatureCelsius).min() ?? 0
    }

    private var globalMax: Double {
        weather.daily.map(\.highTemperatureCelsius).max() ?? 40
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("7-Day")
                    .typeScale(.title)
                    .foregroundStyle(Palette.textPrimary)
                    .padding(.leading, Spacing.pageLeading)

                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(weather.daily.enumerated()), id: \.element.id) { index, day in
                        NavigationLink {
                            DayDetailView(day: day)
                        } label: {
                            DailyRow(
                                day: day,
                                isToday: index == 0,
                                globalMin: globalMin,
                                globalMax: globalMax,
                                currentTemp: index == 0 ? weather.current.temperatureCelsius : nil
                            )
                        }
                        .buttonStyle(.plain)

                        if index < weather.daily.count - 1 {
                            HairlineDivider()
                                .padding(.leading, Spacing.pageLeading)
                        }
                    }
                }

                DataTimestampFooter(weather.current.fetchedAt)
                    .padding(.leading, Spacing.pageLeading)
                    .padding(.top, Spacing.xs)
            }
        }
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        let tempUnit = preferences.temperatureUnit
        guard let first = weather.daily.first else { return String(localized: "No forecast data") }
        let highStr = UnitFormatter.shared.formatTemperature(first.highTemperatureCelsius, unit: tempUnit)
        let lowStr = UnitFormatter.shared.formatTemperature(first.lowTemperatureCelsius, unit: tempUnit)
        return String(localized: "7-day forecast. Today: high \(highStr), low \(lowStr), \(first.dayCondition.description).")
    }
}

struct DailyRow: View {
    let day: DailyForecast
    let isToday: Bool
    let globalMin: Double
    let globalMax: Double
    let currentTemp: Double?
    @Environment(PreferencesManager.self) private var preferences
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var dropIconSize: CGFloat = 7

    var body: some View {
        // At accessibility Dynamic Type sizes (AX1-AX5) the fixed-width columns of
        // the compact row cause scaled text to clip; reflow vertically instead so
        // nothing truncates (PRD §5.3 rule 2 / WCAG 1.4.10).
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                accessibilityLayout
            } else {
                compactLayout
            }
        }
        .padding(.vertical, Spacing.sm)
        .padding(.horizontal, Spacing.pageLeading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabelText)
    }

    private var compactLayout: some View {
        HStack(spacing: Spacing.sm) {
            Text(dayLabel)
                .typeScale(.caption)
                .foregroundStyle(isToday ? Palette.textPrimary : Palette.textSecondary)
                .frame(width: 32, alignment: .leading)

            WeatherIcon(symbolName: day.dayCondition.sfSymbol, size: .small)

            if day.precipitationProbability >= 0.3 {
                HStack(spacing: 1) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: dropIconSize))
                        .foregroundStyle(Palette.precipBlue)
                    Text("\(Int(day.precipitationProbability * 100))")
                        .typeScale(.micro)
                        .monospacedDigit()
                        .foregroundStyle(Palette.precipBlue)
                }
                .frame(width: 28)
            } else {
                Spacer()
                    .frame(width: 28)
            }

            Text(UnitFormatter.shared.formatTemperature(day.lowTemperatureCelsius, unit: preferences.temperatureUnit))
                .typeScale(.caption)
                .monospacedDigit()
                .foregroundStyle(Palette.textTertiary)
                .frame(width: 28, alignment: .trailing)

            TemperatureRangeBar(
                low: day.lowTemperatureCelsius,
                high: day.highTemperatureCelsius,
                globalMin: globalMin,
                globalMax: globalMax,
                currentTemp: currentTemp
            )
            .frame(height: 4)

            Text(UnitFormatter.shared.formatTemperature(day.highTemperatureCelsius, unit: preferences.temperatureUnit))
                .typeScale(.caption)
                .monospacedDigit()
                .foregroundStyle(Palette.textPrimary)
                .frame(width: 28, alignment: .leading)
        }
    }

    // Stacked layout for accessibility sizes: day label, then condition, then the
    // low/high temperatures and precipitation — no fixed column widths, so text
    // wraps rather than truncating. The temperature range bar is omitted here to
    // keep the tall layout legible at very large sizes.
    private var accessibilityLayout: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(dayLabel)
                .typeScale(.caption)
                .foregroundStyle(isToday ? Palette.textPrimary : Palette.textSecondary)

            HStack(spacing: Spacing.sm) {
                WeatherIcon(symbolName: day.dayCondition.sfSymbol, size: .small)
                Text(day.dayCondition.description)
                    .typeScale(.caption)
                    .foregroundStyle(Palette.textSecondary)
            }

            HStack(spacing: Spacing.sm) {
                Text(UnitFormatter.shared.formatTemperature(day.lowTemperatureCelsius, unit: preferences.temperatureUnit))
                    .typeScale(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Palette.textTertiary)

                Text(UnitFormatter.shared.formatTemperature(day.highTemperatureCelsius, unit: preferences.temperatureUnit))
                    .typeScale(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Palette.textPrimary)

                if day.precipitationProbability >= 0.3 {
                    HStack(spacing: 1) {
                        Image(systemName: "drop.fill")
                            .font(.system(size: dropIconSize))
                            .foregroundStyle(Palette.precipBlue)
                        Text("\(Int(day.precipitationProbability * 100))")
                            .typeScale(.micro)
                            .monospacedDigit()
                            .foregroundStyle(Palette.precipBlue)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accessibilityLabelText: String {
        let highStr = UnitFormatter.shared.formatTemperature(day.highTemperatureCelsius, unit: preferences.temperatureUnit)
        let lowStr = UnitFormatter.shared.formatTemperature(day.lowTemperatureCelsius, unit: preferences.temperatureUnit)
        var label = String(localized: "\(dayLabel), \(day.dayCondition.description), high \(highStr), low \(lowStr)")
        if day.precipitationProbability >= 0.3 {
            label += String(localized: ", \(Int(day.precipitationProbability * 100)) percent precipitation")
        }
        return label
    }

    private var dayLabel: String {
        if isToday { return String(localized: "Today") }
        return DateFormatting.weekday(day.date)
    }
}

struct TemperatureRangeBar: View {
    let low: Double
    let high: Double
    let globalMin: Double
    let globalMax: Double
    let currentTemp: Double?

    private var range: Double { max(globalMax - globalMin, 1) }

    private var startFraction: Double {
        (low - globalMin) / range
    }

    private var endFraction: Double {
        (high - globalMin) / range
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.hairline)

                Capsule()
                    .fill(temperatureGradient)
                    .frame(width: max(4, geo.size.width * (endFraction - startFraction)))
                    .offset(x: geo.size.width * startFraction)

                if let current = currentTemp {
                    let fraction = (current - globalMin) / range
                    Circle()
                        .fill(Palette.textPrimary)
                        .frame(width: 6, height: 6)
                        .offset(x: geo.size.width * fraction - 3)
                }
            }
        }
    }

    private var temperatureGradient: LinearGradient {
        LinearGradient(
            colors: [Palette.chartCool, Palette.chartWarm],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}
