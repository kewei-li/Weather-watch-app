#if DEBUG
import SwiftUI

// Launch-argument screen selector for simulator verification without UI
// driving (e.g. `simctl launch ... -debugScreenMap`). DEBUG builds only.
enum DebugScreen {
    case map
    case fullMap
    case alerts
    case particles
    case nightIcons

    static var requested: DebugScreen? {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-debugScreenMap") { return .map }
        if args.contains("-debugScreenFullMap") { return .fullMap }
        if args.contains("-debugScreenAlerts") { return .alerts }
        if args.contains("-debugScreenParticles") { return .particles }
        if args.contains("-debugScreenNightIcons") { return .nightIcons }
        return nil
    }
}

struct DebugScreenHost: View {
    let screen: DebugScreen
    @Environment(\.modelContext) private var modelContext
    @State private var layer: MapLayer = .radar

    private var sampleLocation: SavedLocation {
        SavedLocation(name: "San Francisco", latitude: 37.7749, longitude: -122.4194)
    }

    var body: some View {
        NavigationStack {
            switch screen {
            case .map:
                MapPreviewPage(
                    location: sampleLocation,
                    savedLocations: [sampleLocation],
                    selectedLayer: $layer
                )
            case .fullMap:
                FullScreenMapView(
                    location: sampleLocation,
                    savedLocations: [sampleLocation],
                    selectedLayer: $layer
                )
            case .alerts:
                AlertCenterView(alerts: MockAlertService.sampleAlerts())
            case .particles:
                ZStack {
                    Palette.background.ignoresSafeArea()
                    ParticleEngineView(state: .rain)
                    Text("Rain particles")
                        .typeScale(.caption)
                        .foregroundStyle(Palette.textSecondary)
                }
            case .nightIcons:
                NightIconAudit()
            }
        }
    }
}

/// Verification aid: every weather condition rendered with its NIGHT icon, so a
/// screenshot can confirm none fall back to a sun. DEBUG only.
private struct NightIconAudit: View {
    private let all: [WeatherCondition] = [
        .clear, .partlyCloudy, .haze, .thunderstorm, .rain, .cloudy,
        .heavyRain, .snow, .heavySnow, .fog, .windy, .sleet,
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                ForEach(all, id: \.self) { condition in
                    HStack(spacing: Spacing.sm) {
                        WeatherIcon(symbolName: condition.nightSFSymbol, size: .small)
                            .frame(width: 24)
                        Text(condition.description)
                            .typeScale(.caption)
                            .foregroundStyle(Palette.textPrimary)
                    }
                }
            }
            .padding(.leading, Spacing.pageLeading)
        }
        .navigationTitle("Night")
    }
}
#endif
