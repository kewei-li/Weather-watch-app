import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(PreferencesManager.self) private var preferences
    @Environment(\.modelContext) private var modelContext
    @Environment(SyncCoordinator.self) private var syncCoordinator
    @State private var selectedLocationIndex = 0
    @State private var locations: [SavedLocation] = []
    @State private var weatherData: [UUID: LocationWeather] = [:]
    @State private var alerts: [WeatherAlert] = []
    @State private var selectedMapLayer: MapLayer = .radar
    @State private var isLoading = true
    @State private var alertRefreshToken = UUID()
    @State private var showAddLocation = false

    private let weatherService = WeatherService()
    private let locationStore = LocationStore()
    private let alertService = MockAlertService()

    var currentLocation: SavedLocation? {
        guard !locations.isEmpty, selectedLocationIndex < locations.count else { return nil }
        return locations[selectedLocationIndex]
    }

    var currentWeather: LocationWeather? {
        guard let location = currentLocation else { return nil }
        return weatherData[location.id]
    }

    var body: some View {
        NavigationStack {
            TabView {
                overviewPage
                    .containerRelativeFrame(.vertical)
                    .contentMargins(.bottom, cityIndicatorClearance, for: .scrollContent)
                    .overlay(alignment: .bottom) { cityPageIndicator }
                    .accessibilityLabel(String(localized: "Overview"))

                hourlyPage
                    .containerRelativeFrame(.vertical)
                    .contentMargins(.bottom, cityIndicatorClearance, for: .scrollContent)
                    .overlay(alignment: .bottom) { cityPageIndicator }
                    .accessibilityLabel(String(localized: "Hourly Forecast"))

                dailyPage
                    .containerRelativeFrame(.vertical)
                    .contentMargins(.bottom, cityIndicatorClearance, for: .scrollContent)
                    .overlay(alignment: .bottom) { cityPageIndicator }
                    .accessibilityLabel(String(localized: "7-Day Forecast"))

                mapPage
                    .containerRelativeFrame(.vertical)
                    .accessibilityLabel(String(localized: "Weather Map"))

                locationsPage
                    .containerRelativeFrame(.vertical)
                    .accessibilityLabel(String(localized: "Locations"))
            }
            .tabViewStyle(.verticalPage)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape")
                            .accessibilityLabel(String(localized: "Settings"))
                    }
                }
            }
        }
        .task {
            await loadData()
        }
        .onChange(of: selectedLocationIndex) {
            if let location = currentLocation {
                preferences.lastViewedLocationId = location.id
                Task { await refreshAlerts(for: location) }
            }
        }
    }

    // MARK: - Pages

    @ViewBuilder
    private var overviewPage: some View {
        if let weather = currentWeather, let location = currentLocation {
            OverviewPage(location: location, weather: weather, alerts: alerts)
                .gesture(horizontalSwipeGesture)
        } else if isLoading {
            ProgressView()
        } else {
            emptyState
        }
    }

    @ViewBuilder
    private var hourlyPage: some View {
        if let weather = currentWeather {
            HourlyPage(weather: weather)
                .gesture(horizontalSwipeGesture)
        } else {
            ProgressView()
        }
    }

    @ViewBuilder
    private var dailyPage: some View {
        if let weather = currentWeather {
            DailyPage(weather: weather)
                .gesture(horizontalSwipeGesture)
        } else {
            ProgressView()
        }
    }

    private var mapPage: some View {
        // F6a static preview; excluded from horizontal city switching per PRD §5.1.
        MapPreviewPage(
            location: currentLocation,
            savedLocations: locations,
            selectedLayer: $selectedMapLayer
        )
    }

    private var locationsPage: some View {
        LocationsPage(
            locations: $locations,
            selectedIndex: $selectedLocationIndex,
            onRefresh: { await loadData() }
        )
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("No locations")
                .typeScale(.title)
                .foregroundStyle(Palette.textPrimary)
            Text("Add a location to see weather data")
                .typeScale(.body)
                .foregroundStyle(Palette.textSecondary)
            Button {
                showAddLocation = true
            } label: {
                HStack(spacing: Spacing.sm) {
                    Image(systemName: "plus.circle")
                        .foregroundStyle(Palette.textPrimary)
                    Text("Add Location")
                        .typeScale(.body)
                        .foregroundStyle(Palette.textPrimary)
                }
            }
        }
        .padding(.leading, Spacing.pageLeading)
        .sheet(isPresented: $showAddLocation) {
            AddLocationView { newLocation in
                await addLocation(newLocation)
            }
        }
    }

    /// Horizontal city indicator (discoverability affordance for the swipe =
    /// switch-city interaction). Overlaid BOTTOM-CENTER on the three weather
    /// content pages only, and only with more than one saved city. Deliberately
    /// distinct from the system `.verticalPage` dots on the right edge: a
    /// centered horizontal row, current index emphasized. Non-interactive so it
    /// never competes with the paging container or the horizontal swipe gesture
    /// (PRD §5.1); the Locations list is the VoiceOver alternative (WCAG 2.5.1).
    @ViewBuilder
    private var cityPageIndicator: some View {
        if locations.count > 1 {
            CityPageIndicator(count: locations.count, currentIndex: selectedLocationIndex)
                .padding(.bottom, Spacing.xxs)
        }
    }

    /// Bottom inset reserved on the weather content pages so their last element
    /// (the data-timestamp footer) clears the overlaid city indicator instead
    /// of butting against it. Only reserved when the indicator shows.
    private var cityIndicatorClearance: CGFloat {
        locations.count > 1 ? Spacing.md : 0
    }

    // MARK: - Horizontal Swipe (city switching)

    private var horizontalSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                let horizontal = value.translation.width
                let vertical = value.translation.height
                guard abs(horizontal) > abs(vertical) else { return }

                if horizontal < 0, selectedLocationIndex < locations.count - 1 {
                    withAnimation { selectedLocationIndex += 1 }
                } else if horizontal > 0, selectedLocationIndex > 0 {
                    withAnimation { selectedLocationIndex -= 1 }
                }
            }
    }

    // MARK: - Data Loading

    private func loadData() async {
        isLoading = true
        locations = locationStore.fetchLocations(context: modelContext)

        if let lastId = preferences.lastViewedLocationId,
           let index = locations.firstIndex(where: { $0.id == lastId }) {
            selectedLocationIndex = index
        }

        // Cached-first: seed from the last-known on-disk snapshot so the UI
        // shows real data on the first frame instead of a spinner; the "Data
        // as of" footer conveys its age until the fresh fetch lands below.
        for location in locations where weatherData[location.id] == nil {
            if let cached = await weatherService.cachedWeather(for: location.descriptor) {
                weatherData[location.id] = cached
            }
        }

        for location in locations {
            let desc = location.descriptor
            do {
                let weather = try await weatherService.fetchWeather(for: desc)
                weatherData[location.id] = weather
            } catch {
                // Silently fail per location — keep the cached snapshot shown.
            }
        }

        if let location = currentLocation {
            await refreshAlerts(for: location)
        }
        isLoading = false
    }

    /// Adds a city from the empty-state CTA, reusing the exact path
    /// `LocationsPage` uses: persist, reload weather, then flag the local change
    /// for sync. `loadData()` re-anchors `selectedLocationIndex` and populates
    /// `weatherData`, so the newly added city renders immediately.
    private func addLocation(_ location: SavedLocation) async {
        do {
            try locationStore.addLocation(location, context: modelContext)
            await loadData()
            syncCoordinator.notifyLocalChange(context: modelContext)
        } catch {
            // Location limit reached — handled in UI.
        }
    }

    private func refreshAlerts(for location: SavedLocation) async {
        // Generation token: loadData() and the city-switch onChange handler
        // can both be mid-flight for different cities at once. Whichever call
        // is newest wins by marking itself current before awaiting; a call
        // that finds itself superseded on return drops its (possibly stale
        // or out-of-order) result instead of clobbering a newer one.
        let token = UUID()
        alertRefreshToken = token
        let desc = location.descriptor
        let hadAlerts = !alerts.isEmpty
        let fresh = (try? await alertService.activeAlerts(for: desc)) ?? []
        guard token == alertRefreshToken else { return }
        alerts = fresh
        if hadAlerts && fresh.isEmpty {
            AlertAccessibility.announceCleared()
        }
    }
}

/// A slim, non-interactive horizontal row of dots — one per saved city — with
/// the current index emphasized. Reads as HORIZONTAL (city axis) to distinguish
/// it from the system's right-edge vertical page dots. Purely decorative: hidden
/// from VoiceOver (the Locations list is the accessible equivalent) and passes
/// all touches through so it never interferes with paging or the city-switch
/// swipe gesture.
private struct CityPageIndicator: View {
    let count: Int
    let currentIndex: Int

    var body: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(0..<count, id: \.self) { index in
                let isCurrent = index == currentIndex
                Circle()
                    .fill(isCurrent ? Palette.textPrimary : Palette.textTertiary)
                    .frame(width: isCurrent ? 5 : 4, height: isCurrent ? 5 : 4)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
