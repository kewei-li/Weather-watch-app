import SwiftUI

struct OverviewPage: View {
    let location: SavedLocation
    let weather: LocationWeather
    var alerts: [WeatherAlert] = []
    @Environment(PreferencesManager.self) private var preferences
    /// Uniform height for the mini-strip weather icons so every column has the
    /// same structure — otherwise SF Symbols' differing intrinsic heights make
    /// the time and temperature rows sit at different levels across columns.
    /// Scales with Dynamic Type so nothing clips at AX sizes.
    @ScaledMetric(relativeTo: .caption) private var stripIconHeight: CGFloat = 20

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
                    DataTimestampFooter(weather.current.fetchedAt)
                }
                .padding(.leading, Spacing.pageLeading)
                .padding(.trailing, Spacing.sm)
            }
        }
    }

    // The current city is what CHANGES when you swipe cities, so it must read as
    // an unmistakable, confident label — .body weight in textPrimary — rather
    // than the smallest, greyest element. Kept above the temperature and
    // left-aligned; it stays clearly subordinate to the 54 pt temperature.
    private var locationHeader: some View {
        Text(location.displayName)
            .typeScale(.body)
            .foregroundStyle(Palette.textPrimary)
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
        .accessibilityLabel(String(localized: "Current temperature \(UnitFormatter.shared.formatTemperature(weather.current.temperatureCelsius, unit: preferences.temperatureUnit))"))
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

    /// Non-scrolling by design: ContentView wraps the whole Overview page in a
    /// horizontal DragGesture for city-switching (PRD §5.1). A horizontal
    /// ScrollView here would be a second, same-axis drag-consuming view
    /// nested inside that gesture's region — the identical hazard class the
    /// F6a layer-picker fix eliminated, and CLAUDE.md's pager rule prefers
    /// resolving via navigation-structure isolation over gesture-arbitration
    /// logic. `ViewThatFits` degrades to fewer items rather than clipping at
    /// large Dynamic Type sizes (WCAG 1.4.10) instead of needing to scroll.
    private var miniHourlyStrip: some View {
        let upcoming = Array(weather.hourly.prefix(6))
        return ViewThatFits(in: .horizontal) {
            hourlyStripRow(Array(upcoming.prefix(6)))
            hourlyStripRow(Array(upcoming.prefix(4)))
            hourlyStripRow(Array(upcoming.prefix(3)))
        }
    }

    private func hourlyStripRow(_ hours: [HourlyForecast]) -> some View {
        // .top alignment + a uniform icon-row height make the time row and the
        // temperature row line up across every column.
        HStack(alignment: .top, spacing: Spacing.md) {
            ForEach(hours) { hour in
                VStack(spacing: Spacing.xs) {
                    Text(DateFormatting.hour(hour.date))
                        .typeScale(.micro)
                        .foregroundStyle(Palette.textTertiary)
                    WeatherIcon(symbolName: hour.condition.sfSymbol, size: .small)
                        .frame(height: stripIconHeight)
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
