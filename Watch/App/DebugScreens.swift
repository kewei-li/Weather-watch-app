#if DEBUG
import SwiftUI

// Launch-argument screen selector for simulator verification without UI
// driving (e.g. `simctl launch ... -debugScreenMap`). DEBUG builds only.
enum DebugScreen {
    case map
    case alerts
    case particles

    static var requested: DebugScreen? {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-debugScreenMap") { return .map }
        if args.contains("-debugScreenAlerts") { return .alerts }
        if args.contains("-debugScreenParticles") { return .particles }
        return nil
    }
}

struct DebugScreenHost: View {
    let screen: DebugScreen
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
            }
        }
    }
}
#endif
