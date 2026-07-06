import MapKit
import SwiftUI

// MARK: - Map Layer (F6, PRD §6.6)

/// Data layers available on the weather map.
///
/// MOCK NOTE vs PRD §6.6: in the shipping product each layer corresponds to a
/// server-composited raster (base map + data layer + legend + timestamp).
/// No tile/composite server exists yet, so each layer is mocked as a
/// semi-transparent tint overlay drawn from Palette tokens on top of a plain
/// MapKit base map. Legend labels and the "no data" state are real UI; the
/// pixels underneath are not real weather data.
enum MapLayer: String, CaseIterable, Identifiable, Sendable {
    case radar
    case temperature
    case uv
    case aqi
    case pollen

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .radar: return String(localized: "Radar")
        case .temperature: return String(localized: "Temperature")
        case .uv: return String(localized: "UV")
        case .aqi: return String(localized: "AQI")
        case .pollen: return String(localized: "Pollen")
        }
    }

    /// Mock tint simulating the layer's composited data overlay.
    /// Colors come exclusively from Palette tokens (CLAUDE.md hard rule).
    var tint: Color {
        switch self {
        case .radar: return Palette.precipBlue
        case .temperature: return Palette.chartWarm
        case .uv: return Palette.cautionAmber
        case .aqi: return Palette.chartCool
        case .pollen: return Palette.cautionAmber
        }
    }

    /// Legend labels for the layer's color ramp (PRD §6.6 acceptance:
    /// every layer ships with a legend explaining the color band).
    var legendLabels: [String] {
        // Disambiguated explicit keys: a bare "Light" would collide with the
        // theme key "Light" ("浅色"), so every band uses a layer-scoped key.
        // uv and pollen share the "legend.level.*" keys — identical en AND zh.
        switch self {
        case .radar:
            return [
                String(localized: "legend.precip.light", defaultValue: "Light"),
                String(localized: "legend.precip.moderate", defaultValue: "Moderate"),
                String(localized: "legend.precip.heavy", defaultValue: "Heavy")
            ]
        case .temperature:
            return [
                String(localized: "legend.temp.cold", defaultValue: "Cold"),
                String(localized: "legend.temp.mild", defaultValue: "Mild"),
                String(localized: "legend.temp.hot", defaultValue: "Hot")
            ]
        case .uv:
            return [
                String(localized: "legend.level.low", defaultValue: "Low"),
                String(localized: "legend.level.moderate", defaultValue: "Moderate"),
                String(localized: "legend.level.high", defaultValue: "High")
            ]
        case .aqi:
            return [
                String(localized: "legend.aqi.good", defaultValue: "Good"),
                String(localized: "legend.aqi.moderate", defaultValue: "Moderate"),
                String(localized: "legend.aqi.unhealthy", defaultValue: "Unhealthy")
            ]
        case .pollen:
            return [
                String(localized: "legend.level.low", defaultValue: "Low"),
                String(localized: "legend.level.moderate", defaultValue: "Moderate"),
                String(localized: "legend.level.high", defaultValue: "High")
            ]
        }
    }

    /// MOCK: pollen pretends to have no coverage for the current area, to
    /// exercise PRD §6.6 F6a rule 5 — layers without data are grayed out and
    /// captioned "No data for this area". Replace with a real coverage check
    /// once the composite server exists.
    var mockHasData: Bool {
        self != .pollen
    }
}

// MARK: - F6a Static Map Preview (PRD §5.1, §6.6)

/// F6a — the static map preview that lives INSIDE the vertical paging
/// container.
///
/// Gesture hard rule (CLAUDE.md 手势与导航铁律): nothing inside the paging
/// container may consume drag gestures. The map here is rendered with
/// `interactionModes: []` (an empty set) and `allowsHitTesting(false)`, so it
/// consumes no gestures at all; the only interaction is a tap (NavigationLink)
/// that pushes the full-screen interactive map (F6b) outside the pager.
///
/// MOCK NOTES vs PRD §6.6 F6a:
/// - The server-composited preview image ("地点 × 图层 × 固定视野" pre-render)
///   is mocked with a live-but-inert SwiftUI `Map` plus a Palette-token tint
///   overlay. Once the composite server exists, replace the ZStack in
///   `mapPreview(for:)` with a cached `Image` and delete the MapKit import.
/// - Cache/staleness rules (radar ≤ 10 min, UV/AQI/pollen ≤ 60 min) are not
///   implemented; `dataTimestamp` is simply stamped when a layer is chosen to
///   mock the timestamp baked into the composited image.
@MainActor
struct MapPreviewPage: View {
    let location: SavedLocation?
    let savedLocations: [SavedLocation]
    @Binding var selectedLayer: MapLayer

    /// MOCK: stands in for the data timestamp baked into the server composite.
    @State private var dataTimestamp = Date()
    @State private var showingLayerPicker = false

    init(
        location: SavedLocation?,
        savedLocations: [SavedLocation],
        selectedLayer: Binding<MapLayer>
    ) {
        self.location = location
        self.savedLocations = savedLocations
        self._selectedLayer = selectedLayer
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("Map")
                    .typeScale(.title)
                    .foregroundStyle(Palette.textPrimary)
                    .padding(.leading, Spacing.pageLeading)

                if let location {
                    layerPickerButton

                    mapPreview(for: location)
                        .padding(.horizontal, Spacing.pageLeading)

                    legendStrip
                        .padding(.leading, Spacing.pageLeading)

                    if !selectedLayer.mockHasData {
                        SecondaryText(String(localized: "No data for this area"), scale: .caption)
                            .padding(.leading, Spacing.pageLeading)
                    }

                    dataCaption
                        .padding(.leading, Spacing.pageLeading)
                } else {
                    emptyState
                }
            }
            .padding(.bottom, Spacing.sm)
        }
        .sheet(isPresented: $showingLayerPicker) {
            MapLayerPickerSheet(selectedLayer: layerSelectionBinding)
        }
    }

    // MARK: - Layer Picker

    /// A single non-scrolling tap target that opens the same sheet-backed
    /// picker F6b uses. Replaces an earlier horizontal `ScrollView` chip strip,
    /// which — despite being safe against vertical paging in practice — was a
    /// drag-consuming view placed inside the paging container, violating
    /// CLAUDE.md's unconditional pager rule ("分页容器内禁止放置任何消费拖动手势
    /// 的视图") and PRD §6.6 F6a rule 1 ("页内无可拖动元素"). A tap-only button
    /// has no gesture recognizer that can claim a drag at all.
    private var layerPickerButton: some View {
        Button {
            showingLayerPicker = true
        } label: {
            HStack(spacing: Spacing.xs) {
                Text(selectedLayer.displayName)
                    .typeScale(.caption)
                    .foregroundStyle(Palette.textPrimary)
                Image(systemName: "chevron.up.chevron.down")
                    .typeScale(.micro)
                    .foregroundStyle(Palette.textTertiary)
            }
            .padding(.horizontal, Spacing.sm)
            // >= 24x24 pt tap target (WCAG 2.5.8)
            .frame(minHeight: 24)
            .overlay(
                Capsule().stroke(Palette.hairline, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .contentShape(Capsule())
        .padding(.leading, Spacing.pageLeading)
        .accessibilityLabel(String(localized: "Map layer"))
        .accessibilityValue(selectedLayer.displayName)
        .accessibilityHint(String(localized: "Chooses the weather data layer"))
    }

    private var layerSelectionBinding: Binding<MapLayer> {
        Binding(
            get: { selectedLayer },
            set: { newValue in
                guard newValue != selectedLayer else { return }
                selectedLayer = newValue
                // MOCK: a real implementation would fetch the cached composite
                // for this layer and surface its server-side timestamp instead.
                dataTimestamp = Date()
            }
        )
    }

    // MARK: - Map Preview

    private func mapPreview(for location: SavedLocation) -> some View {
        NavigationLink {
            // F6b is pushed OUTSIDE the paging container, so its drags can
            // never flip pages — structural isolation per PRD §5.1.
            FullScreenMapView(
                location: location,
                savedLocations: savedLocations,
                selectedLayer: $selectedLayer
            )
        } label: {
            ZStack {
                // Static ~100 km view. Empty interaction set + hit testing off:
                // this view can never consume a drag inside the pager.
                Map(
                    position: .constant(previewCamera(for: location)),
                    interactionModes: []
                ) {
                    Annotation(coordinate: coordinate(of: location)) {
                        ZStack {
                            Circle()
                                .fill(Palette.background)
                                .frame(width: 8, height: 8)
                            Circle()
                                .fill(Palette.textPrimary)
                                .frame(width: 5, height: 5)
                        }
                    } label: {
                        EmptyView()
                    }
                }
                .allowsHitTesting(false)

                // MOCK data layer: tint overlay standing in for the
                // server-composited raster; grayed when the layer has no data.
                Rectangle()
                    .fill(previewOverlayTint)
                    .allowsHitTesting(false)
            }
            .frame(height: 96)
            .clipped()
            .overlay(Rectangle().stroke(Palette.hairline, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        // Collapse the live Map's own accessibility subtree (e.g. the
        // annotation) before applying the single explicit label — matches
        // FullScreenMapView.mapElement and AlertBannerView/AlertCenterView.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mapAccessibilityLabel)
        .accessibilityHint(String(localized: "Opens the full-screen interactive map"))
    }

    private func previewCamera(for location: SavedLocation) -> MapCameraPosition {
        // ~100 km field of view per PRD §6.6 F6a (fixed-radius preview).
        .camera(MapCamera(centerCoordinate: coordinate(of: location), distance: 100_000))
    }

    private func coordinate(of location: SavedLocation) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)
    }

    private var previewOverlayTint: Color {
        selectedLayer.mockHasData
            ? selectedLayer.tint.opacity(0.25)
            : Palette.particleCloudGray.opacity(0.45)
    }

    private var mapAccessibilityLabel: String {
        var label = String(localized: "Weather map, \(selectedLayer.displayName) layer, data as of \(dataTimeString)")
        if !selectedLayer.mockHasData {
            label += String(localized: ", no data for this area")
        }
        return label
    }

    // MARK: - Legend

    private var legendStrip: some View {
        // ViewThatFits reflows to a vertical stack instead of clipping when
        // scaled labels at large Dynamic Type sizes overflow the screen width
        // (WCAG 1.4.10 / PRD §5.3 rule 2: "特大字号下布局纵向重排、不截断").
        ViewThatFits(in: .horizontal) {
            legendSwatches(axis: .horizontal)
            legendSwatches(axis: .vertical)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            String(localized: "Legend: \(selectedLayer.legendLabels.joined(separator: ", "))")
        )
    }

    private enum LegendAxis { case horizontal, vertical }

    private func legendSwatches(axis: LegendAxis) -> some View {
        let labels = selectedLayer.legendLabels
        let entries = ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
            HStack(spacing: Spacing.xxs) {
                Rectangle()
                    .fill(legendSwatchColor(index: index, count: labels.count))
                    .frame(width: 8, height: 8)
                Text(label)
                    .typeScale(.micro)
                    .foregroundStyle(
                        selectedLayer.mockHasData
                            ? Palette.textSecondary
                            : Palette.textTertiary
                    )
            }
        }
        return Group {
            switch axis {
            case .horizontal:
                HStack(spacing: Spacing.sm) { entries }
            case .vertical:
                VStack(alignment: .leading, spacing: Spacing.xxs) { entries }
            }
        }
    }

    private func legendSwatchColor(index: Int, count: Int) -> Color {
        // Graduated opacities of the layer tint mock the color ramp; the layer
        // is grayed out when it has no data (PRD §6.6 F6a rule 5).
        let base = selectedLayer.mockHasData ? selectedLayer.tint : Palette.particleCloudGray
        guard count > 1 else { return base.opacity(0.8) }
        let opacity = 0.25 + 0.55 * Double(index) / Double(count - 1)
        return base.opacity(opacity)
    }

    // MARK: - Captions & Empty State

    private var dataCaption: some View {
        Text("Data as of \(dataTimeString)")
            .typeScale(.caption)
            .monospacedDigit()
            .foregroundStyle(Palette.textTertiary)
    }

    private var dataTimeString: String {
        DateFormatting.clock(dataTimestamp)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("No location")
                .typeScale(.title)
                .foregroundStyle(Palette.textPrimary)
            Text("Add a location to see the weather map.")
                .typeScale(.body)
                .foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, Spacing.pageLeading)
    }
}
