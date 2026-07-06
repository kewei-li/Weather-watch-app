//
//  WeatherWidgets.swift
//  WeatherWidgets (watchOS complication extension)
//
//  Fully self-contained WidgetKit extension for PRD section 6.8:
//  - CurrentTempWidget: .accessoryCircular / .accessoryCorner
//  - TempRangeWidget:   .accessoryRectangular
//  - PrecipWidget:      .accessoryInline
//
//  This target cannot import the main app module. All data is mocked
//  locally until an App Groups entitlement enables real data sharing.
//

import SwiftUI
import WidgetKit

// MARK: - Timeline Entry

// Note: this type is intentionally NOT declared `Sendable`. WidgetKit's
// `TimelineEntryRelevance` is not `Sendable` (WidgetKit ships as a Swift 5
// module), and none of `TimelineEntry`/`TimelineProvider`/`Timeline`/
// `StaticConfiguration` require the entry to be `Sendable` — the provider's
// completion handlers are `@preconcurrency @Sendable` and receive locally
// built values by argument, which crosses no isolation boundary. Adding a
// stored `relevance` while keeping `Sendable` would require `@unchecked`,
// which is disallowed, so the unnecessary conformance is dropped instead.
struct WeatherEntry: TimelineEntry {
    let date: Date
    let locationName: String
    let temperatureCelsius: Double
    let highTemperatureCelsius: Double
    let lowTemperatureCelsius: Double
    let conditionName: String
    let conditionSymbol: String
    /// 0.0 ... 1.0
    let precipitationProbability: Double
    /// Smart Stack relevance signal (PRD §6.8). Higher when precipitation is
    /// likely, so wet-weather entries are promoted above calm ones. `nil` would
    /// fall back to the system's default (unranked) relevance.
    let relevance: TimelineEntryRelevance?

    /// Mock conditions: 22.2 C (72 F), partly cloudy, H 25 C / L 15 C, 40% precip.
    static func mock(date: Date, temperatureDelta: Double = 0) -> WeatherEntry {
        let precipitationProbability = 0.4
        return WeatherEntry(
            date: date,
            locationName: "San Francisco",
            temperatureCelsius: 22.2 + temperatureDelta,
            highTemperatureCelsius: 25,
            lowTemperatureCelsius: 15,
            conditionName: "Partly Cloudy",
            conditionSymbol: "cloud.sun.fill",
            precipitationProbability: precipitationProbability,
            relevance: Self.relevance(forPrecipitationProbability: precipitationProbability)
        )
    }

    /// Maps a precipitation probability (0...1) to a Smart Stack relevance whose
    /// score rises with the chance of precipitation — imminent wet weather
    /// outranks calm entries. The modest one-hour duration keeps the boost brief
    /// so a stale high score does not linger on the Smart Stack.
    static func relevance(forPrecipitationProbability probability: Double) -> TimelineEntryRelevance {
        let score = Float(min(max(probability, 0), 1))
        return TimelineEntryRelevance(score: score, duration: 60 * 60)
    }
}

// MARK: - Formatting

enum WeatherWidgetFormat {
    /// Locale-aware short temperature, e.g. "72°" (US) or "22°" (metric locales).
    static func temperature(_ celsius: Double) -> String {
        Measurement(value: celsius, unit: UnitTemperature.celsius)
            .formatted(
                .measurement(
                    width: .narrow,
                    usage: .weather,
                    numberFormatStyle: .number.precision(.fractionLength(0))
                )
            )
    }

    /// Precipitation probability as a whole percent, e.g. "40%".
    static func precipitationPercent(_ probability: Double) -> String {
        let percent = Int((probability * 100).rounded())
        return "\(percent)%"
    }
}

// MARK: - Timeline Provider

struct WeatherTimelineProvider: TimelineProvider {
    /// Slight hour-over-hour variation applied to the mock temperature.
    private static let hourlyTemperatureDeltas: [Double] = [0.0, 0.6, 1.1, 0.8, 0.2, -0.4]

    func placeholder(in context: Context) -> WeatherEntry {
        .mock(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (WeatherEntry) -> Void) {
        completion(.mock(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<WeatherEntry>) -> Void) {
        let calendar = Calendar.current
        let now = Date.now
        let entries: [WeatherEntry] = Self.hourlyTemperatureDeltas.enumerated().compactMap { offset, delta in
            guard let entryDate = calendar.date(byAdding: .hour, value: offset, to: now) else {
                return nil
            }
            return .mock(date: entryDate, temperatureDelta: delta)
        }
        // Each entry carries a precipitation-based `relevance` (see
        // WeatherEntry.mock / .relevance(forPrecipitationProbability:)), so the
        // Smart Stack can promote the widget when wet weather is imminent.
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - Current Temperature (circular + corner)

struct CurrentTempWidgetView: View {
    @Environment(\.widgetFamily) private var family

    let entry: WeatherEntry

    private var temperatureText: String {
        WeatherWidgetFormat.temperature(entry.temperatureCelsius)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCorner:
                cornerBody
            default:
                circularBody
            }
        }
        .containerBackground(.clear, for: .widget)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.locationName), \(temperatureText), \(entry.conditionName)")
    }

    private var circularBody: some View {
        ZStack {
            AccessoryWidgetBackground()
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                Image(systemName: entry.conditionSymbol)
                    .font(.caption2)
                    .symbolRenderingMode(.hierarchical)
                    .widgetAccentable()
                Text(temperatureText)
                    .font(.headline)
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }
        }
    }

    private var cornerBody: some View {
        Image(systemName: entry.conditionSymbol)
            .font(.title3)
            .symbolRenderingMode(.hierarchical)
            .widgetAccentable()
            .widgetLabel {
                Text(temperatureText)
                    .monospacedDigit()
            }
    }
}

struct CurrentTempWidget: Widget {
    let kind: String = "CurrentTempWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeatherTimelineProvider()) { entry in
            CurrentTempWidgetView(entry: entry)
        }
        .configurationDisplayName("Current Temperature")
        .description("Current temperature and conditions at a glance.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner])
    }
}

// MARK: - Temperature Range (rectangular)

struct TempRangeWidgetView: View {
    let entry: WeatherEntry

    private var temperatureText: String {
        WeatherWidgetFormat.temperature(entry.temperatureCelsius)
    }

    private var highText: String {
        WeatherWidgetFormat.temperature(entry.highTemperatureCelsius)
    }

    private var lowText: String {
        WeatherWidgetFormat.temperature(entry.lowTemperatureCelsius)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(entry.locationName)
                .font(.headline)
                .lineLimit(1)
                .widgetAccentable()
            HStack(spacing: 4) {
                Image(systemName: entry.conditionSymbol)
                    .symbolRenderingMode(.hierarchical)
                Text(entry.conditionName)
                    .lineLimit(1)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(temperatureText)
                    .font(.title3)
                    .monospacedDigit()
                Text("H \(highText)  L \(lowText)")
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.clear, for: .widget)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(entry.locationName), \(temperatureText), \(entry.conditionName), high \(highText), low \(lowText)"
        )
    }
}

struct TempRangeWidget: Widget {
    let kind: String = "TempRangeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeatherTimelineProvider()) { entry in
            TempRangeWidgetView(entry: entry)
        }
        .configurationDisplayName("Temperature Range")
        .description("Location, conditions, and today's high and low.")
        .supportedFamilies([.accessoryRectangular])
    }
}

// MARK: - Precipitation (inline)

struct PrecipWidgetView: View {
    let entry: WeatherEntry

    private var temperatureText: String {
        WeatherWidgetFormat.temperature(entry.temperatureCelsius)
    }

    private var precipText: String {
        WeatherWidgetFormat.precipitationPercent(entry.precipitationProbability)
    }

    var body: some View {
        Text("\(temperatureText) · \(entry.conditionName) \(precipText)")
            .monospacedDigit()
            .containerBackground(.clear, for: .widget)
            .accessibilityLabel(
                "\(temperatureText), \(entry.conditionName), \(precipText) chance of precipitation"
            )
    }
}

struct PrecipWidget: Widget {
    let kind: String = "PrecipWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeatherTimelineProvider()) { entry in
            PrecipWidgetView(entry: entry)
        }
        .configurationDisplayName("Precipitation")
        .description("Temperature with chance of precipitation.")
        .supportedFamilies([.accessoryInline])
    }
}

// MARK: - Bundle

@main
struct WeatherWidgetsBundle: WidgetBundle {
    var body: some Widget {
        CurrentTempWidget()
        TempRangeWidget()
        PrecipWidget()
    }
}
