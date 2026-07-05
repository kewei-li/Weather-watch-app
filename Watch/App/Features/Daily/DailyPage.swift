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
            }
        }
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        let tempUnit = preferences.temperatureUnit
        guard let first = weather.daily.first else { return "No forecast data" }
        let highStr = UnitFormatter.shared.formatTemperature(first.highTemperatureCelsius, unit: tempUnit)
        let lowStr = UnitFormatter.shared.formatTemperature(first.lowTemperatureCelsius, unit: tempUnit)
        return "7-day forecast. Today: high \(highStr), low \(lowStr), \(first.dayCondition.description)."
    }
}

struct DailyRow: View {
    let day: DailyForecast
    let isToday: Bool
    let globalMin: Double
    let globalMax: Double
    let currentTemp: Double?
    @Environment(PreferencesManager.self) private var preferences

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Text(dayLabel)
                .typeScale(.caption)
                .foregroundStyle(isToday ? Palette.textPrimary : Palette.textSecondary)
                .frame(width: 32, alignment: .leading)

            WeatherIcon(symbolName: day.dayCondition.sfSymbol, size: .small)

            if day.precipitationProbability >= 0.3 {
                HStack(spacing: 1) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 7))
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
        .padding(.vertical, Spacing.sm)
        .padding(.horizontal, Spacing.pageLeading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(dayLabel), \(day.dayCondition.description), high \(UnitFormatter.shared.formatTemperature(day.highTemperatureCelsius, unit: preferences.temperatureUnit)), low \(UnitFormatter.shared.formatTemperature(day.lowTemperatureCelsius, unit: preferences.temperatureUnit))\(day.precipitationProbability >= 0.3 ? ", \(Int(day.precipitationProbability * 100)) percent precipitation" : "")")
    }

    private var dayLabel: String {
        if isToday { return "Today" }
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return formatter.string(from: day.date)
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
