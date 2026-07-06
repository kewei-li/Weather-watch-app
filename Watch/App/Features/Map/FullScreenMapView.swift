import MapKit
import SwiftUI
import WatchKit

// MARK: - F6b Full-Screen Interactive Map (PRD §5.1, §6.6)

/// F6b — the full-screen interactive map, pushed OUTSIDE the vertical paging
/// container. Because it is a pushed destination and not a page, any drag in
/// here only pans the map and can never flip functional pages — the gesture
/// conflict is eliminated structurally (PRD §5.1 例外区 rule 1).
///
/// Interaction model:
/// - Drag = pan (Map interactionModes is `[.pan]` only, so MapKit's native
///   crown zoom is disabled and the custom crown binding below owns the crown).
/// - Digital Crown = zoom, locked to THREE detents (~25 / 100 / 400 km camera
///   distance) with a `.click` haptic on each detent change (PRD §6.6 F6b 2).
/// - Enters at the 100 km detent, matching F6a's fixed preview field of view,
///   and inherits F6a's layer via the binding; layer changes made here write
///   back through the binding so F6a keeps the last choice on return.
///
/// MOCK NOTES vs PRD §6.6 F6b:
/// - The raster tile overlay (base map + weather tiles) is mocked as a
///   full-screen Palette-token tint, same approach as F6a. Replace the
///   Rectangle in `mapElement` with real tile overlays once the server exists.
/// - Radar "last hour" frame playback (3-6 frames) is omitted — it requires
///   server-rendered frames that do not exist yet.
/// - The 300 ms pan-debounce before requesting new viewport data (PRD §6.6
///   F6b 4) is not implemented because no viewport data is requested; wire it
///   into `onMapCameraChange` when real data arrives.
///
/// Accessibility (WCAG 2.5.7 drag alternative — mandatory per CLAUDE.md):
/// the map exposes custom actions Pan North/South/East/West (each shifts the
/// center by ~1/3 of the current span), Zoom In, Zoom Out and Recenter, plus
/// an adjustable (rotor) action mapping increment/decrement to zoom.
@MainActor
struct FullScreenMapView: View {
    /// Three locked zoom detents: ~25 / 100 / 400 km camera distance.
    private static let zoomDistances: [Double] = [25_000, 100_000, 400_000]
    private static let zoomLabels: [String] = ["25 km", "100 km", "400 km"]

    let location: SavedLocation?
    let savedLocations: [SavedLocation]
    @Binding var selectedLayer: MapLayer

    @Environment(\.dismiss) private var dismiss
    @State private var zoomDetent: Int
    @State private var crownValue: Double
    @State private var mapCenter: CLLocationCoordinate2D
    @State private var position: MapCameraPosition
    @State private var showingLayerPicker = false

    init(
        location: SavedLocation?,
        savedLocations: [SavedLocation],
        selectedLayer: Binding<MapLayer>
    ) {
        self.location = location
        self.savedLocations = savedLocations
        self._selectedLayer = selectedLayer

        let center = CLLocationCoordinate2D(
            latitude: location?.latitude ?? 0,
            longitude: location?.longitude ?? 0
        )
        // Enter at 100 km — the same field of view as the F6a preview.
        let initialDetent = 1
        self._zoomDetent = State(initialValue: initialDetent)
        self._crownValue = State(initialValue: Double(initialDetent))
        self._mapCenter = State(initialValue: center)
        self._position = State(initialValue: .camera(
            MapCamera(centerCoordinate: center, distance: Self.zoomDistances[initialDetent])
        ))
    }

    var body: some View {
        Group {
            if location != nil {
                interactiveMap
            } else {
                emptyState
            }
        }
        .navigationTitle("Map")
        // The full-screen Map consumes drags for panning, which can swallow the
        // system left-edge back swipe — so the default back chevron is hidden
        // and replaced with an always-visible, map-consistent back button that
        // reliably returns to the weather pages (the "main feed").
        .navigationBarBackButtonHidden(true)
        .overlay(alignment: .topLeading) {
            backButton
                .padding(Spacing.sm)
        }
    }

    // MARK: - Interactive Map

    private var interactiveMap: some View {
        mapElement
            .overlay(alignment: .topTrailing) {
                layerMenuButton
                    .padding(Spacing.sm)
            }
            .overlay(alignment: .bottomTrailing) {
                recenterButton
                    .padding(Spacing.sm)
            }
            .overlay(alignment: .bottomLeading) {
                zoomCaption
                    .padding(Spacing.sm)
            }
            .focusable()
            .digitalCrownRotation(
                $crownValue,
                from: 0,
                through: Double(Self.zoomDistances.count - 1),
                by: 1,
                sensitivity: .low,
                isContinuous: false,
                isHapticFeedbackEnabled: false
            )
            .onChange(of: crownValue) { _, newValue in
                crownDidChange(to: newValue)
            }
            .sheet(isPresented: $showingLayerPicker) {
                MapLayerPickerSheet(selectedLayer: $selectedLayer)
            }
    }

    private var mapElement: some View {
        ZStack {
            Map(position: $position, interactionModes: [.pan]) {
                // PRD §6.6 F6b 3: annotate every saved location.
                ForEach(savedLocations, id: \.id) { saved in
                    Annotation(
                        coordinate: CLLocationCoordinate2D(
                            latitude: saved.latitude,
                            longitude: saved.longitude
                        )
                    ) {
                        ZStack {
                            Circle()
                                .fill(Palette.background)
                                .frame(width: 8, height: 8)
                            Circle()
                                .fill(Palette.textPrimary)
                                .frame(width: 5, height: 5)
                        }
                    } label: {
                        Text(saved.displayName)
                            .typeScale(.micro)
                    }
                }
            }
            .onMapCameraChange(frequency: .onEnd) { context in
                mapCenter = context.camera.centerCoordinate
            }

            // MOCK data layer: tint overlay standing in for raster weather
            // tiles; grayed when the layer has no data. Never intercepts pans.
            Rectangle()
                .fill(layerOverlayTint)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mapAccessibilityLabel)
        .accessibilityValue(String(localized: "Zoom \(Self.zoomLabels[zoomDetent])"))
        // WCAG 2.5.7: non-drag alternatives for pan, zoom and recenter.
        .accessibilityAction(named: String(localized: "Pan North")) { pan(.north) }
        .accessibilityAction(named: String(localized: "Pan South")) { pan(.south) }
        .accessibilityAction(named: String(localized: "Pan East")) { pan(.east) }
        .accessibilityAction(named: String(localized: "Pan West")) { pan(.west) }
        .accessibilityAction(named: String(localized: "Zoom In")) { zoomIn() }
        .accessibilityAction(named: String(localized: "Zoom Out")) { zoomOut() }
        .accessibilityAction(named: String(localized: "Recenter")) { recenter() }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: zoomIn()
            case .decrement: zoomOut()
            @unknown default: break
            }
        }
    }

    private var layerOverlayTint: Color {
        selectedLayer.mockHasData
            ? selectedLayer.tint.opacity(0.25)
            : Palette.particleCloudGray.opacity(0.35)
    }

    private var mapAccessibilityLabel: String {
        var label = String(localized: "Weather map, \(selectedLayer.displayName) layer")
        if let location {
            label += String(localized: ", centered near \(location.displayName)")
        }
        if !selectedLayer.mockHasData {
            label += String(localized: ", no data for this area")
        }
        return label
    }

    // MARK: - Controls

    private var backButton: some View {
        Button {
            dismiss()
        } label: {
            controlIcon("chevron.backward")
        }
        .buttonStyle(.plain)
        .contentShape(Circle())
        .accessibilityLabel(String(localized: "Back"))
        .accessibilityHint(String(localized: "Returns to the weather pages"))
    }

    private var layerMenuButton: some View {
        Button {
            showingLayerPicker = true
        } label: {
            controlIcon("square.3.layers.3d")
        }
        .buttonStyle(.plain)
        .contentShape(Circle())
        .accessibilityLabel(String(localized: "Map layer"))
        .accessibilityValue(selectedLayer.displayName)
        .accessibilityHint(String(localized: "Chooses the weather data layer"))
    }

    private var recenterButton: some View {
        Button {
            recenter()
        } label: {
            controlIcon("scope")
        }
        .buttonStyle(.plain)
        .contentShape(Circle())
        .accessibilityLabel(String(localized: "Recenter map"))
        .accessibilityHint(String(localized: "Returns the map to \(location?.displayName ?? String(localized: "the selected location"))"))
    }

    /// Circular control affordance floated over the map. Uses the background
    /// token at reduced opacity so the glyph stays legible over arbitrary map
    /// imagery — a deliberate, documented exception to the "no fill colors in
    /// the content layer" rule, which targets content typography, not map
    /// controls. 32x32 pt >= the 24 pt minimum target (WCAG 2.5.8).
    private func controlIcon(_ systemName: String) -> some View {
        ZStack {
            Circle()
                .fill(Palette.background.opacity(0.7))
            Circle()
                .stroke(Palette.hairline, lineWidth: 0.5)
            Image(systemName: systemName)
                .typeScale(.caption)
                .foregroundStyle(Palette.textPrimary)
        }
        .frame(width: 32, height: 32)
    }

    private var zoomCaption: some View {
        Text(Self.zoomLabels[zoomDetent])
            .typeScale(.micro)
            .monospacedDigit()
            .foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, Spacing.xs)
            .padding(.vertical, Spacing.xxs)
            .background(Palette.background.opacity(0.7), in: Capsule())
            // The zoom level is already spoken via the map's accessibilityValue.
            .accessibilityHidden(true)
    }

    // MARK: - Zoom (three locked detents)

    private func crownDidChange(to newValue: Double) {
        let detent = clampedDetent(Int(newValue.rounded()))
        guard detent != zoomDetent else { return }
        zoomDetent = detent
        WKInterfaceDevice.current().play(.click)
        moveCamera(to: mapCenter)
    }

    private func zoomIn() {
        setZoom(detent: zoomDetent - 1)
    }

    private func zoomOut() {
        setZoom(detent: zoomDetent + 1)
    }

    private func setZoom(detent: Int) {
        let clamped = clampedDetent(detent)
        guard clamped != zoomDetent else { return }
        zoomDetent = clamped
        // Keep the crown binding in sync; crownDidChange sees an unchanged
        // detent afterwards and no-ops, so the click never fires twice.
        crownValue = Double(clamped)
        WKInterfaceDevice.current().play(.click)
        moveCamera(to: mapCenter)
    }

    private func clampedDetent(_ detent: Int) -> Int {
        min(max(detent, 0), Self.zoomDistances.count - 1)
    }

    // MARK: - Pan & Recenter

    private enum PanDirection {
        case north, south, east, west
    }

    /// Non-drag pan alternative (WCAG 2.5.7): shifts the center by ~1/3 of the
    /// current visible span in the given direction.
    private func pan(_ direction: PanDirection) {
        let stepMeters = Self.zoomDistances[zoomDetent] / 3
        let metersPerDegreeLatitude = 111_000.0
        var center = mapCenter

        switch direction {
        case .north:
            center.latitude += stepMeters / metersPerDegreeLatitude
        case .south:
            center.latitude -= stepMeters / metersPerDegreeLatitude
        case .east:
            center.longitude += stepMeters / metersPerDegreeLongitude(at: center.latitude)
        case .west:
            center.longitude -= stepMeters / metersPerDegreeLongitude(at: center.latitude)
        }

        center.latitude = min(max(center.latitude, -85), 85)
        if center.longitude > 180 { center.longitude -= 360 }
        if center.longitude < -180 { center.longitude += 360 }

        mapCenter = center
        moveCamera(to: center)
    }

    private func metersPerDegreeLongitude(at latitude: Double) -> Double {
        let radians = latitude * .pi / 180
        return max(111_000.0 * cos(radians), 20_000)
    }

    /// Returns the camera to the selected location at the current zoom detent.
    private func recenter() {
        guard let location else { return }
        let center = CLLocationCoordinate2D(
            latitude: location.latitude,
            longitude: location.longitude
        )
        mapCenter = center
        moveCamera(to: center)
    }

    private func moveCamera(to center: CLLocationCoordinate2D) {
        position = .camera(
            MapCamera(centerCoordinate: center, distance: Self.zoomDistances[zoomDetent])
        )
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("No location")
                .typeScale(.title)
                .foregroundStyle(Palette.textPrimary)
            Text("Add a location to view the weather map.")
                .typeScale(.body)
                .foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, Spacing.pageLeading)
    }
}

// MARK: - Layer Picker Sheet

/// Layer "menu" shared by F6a and F6b. SwiftUI `Menu` is unavailable on
/// watchOS, so the menu is a sheet-backed list — same semantics: switches the
/// layer and writes back through the binding so the other side keeps the
/// last selection.
@MainActor
struct MapLayerPickerSheet: View {
    @Binding var selectedLayer: MapLayer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(MapLayer.allCases) { layer in
                    Button {
                        selectedLayer = layer
                        dismiss()
                    } label: {
                        HStack(spacing: Spacing.sm) {
                            Text(layer.displayName)
                                .typeScale(.body)
                                .foregroundStyle(Palette.textPrimary)
                            Spacer()
                            if layer == selectedLayer {
                                Image(systemName: "checkmark")
                                    .typeScale(.caption)
                                    .foregroundStyle(Palette.textPrimary)
                            }
                        }
                    }
                    .accessibilityLabel(layer.displayName)
                    .accessibilityAddTraits(layer == selectedLayer ? [.isSelected] : [])
                }
            }
            .navigationTitle("Layer")
        }
    }
}
