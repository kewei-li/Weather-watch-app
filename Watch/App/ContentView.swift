import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(PreferencesManager.self) private var preferences
    @Environment(\.modelContext) private var modelContext
    @State private var selectedLocationIndex = 0
    @State private var locations: [SavedLocation] = []
    @State private var weatherData: [UUID: LocationWeather] = [:]
    @State private var alerts: [WeatherAlert] = []
    @State private var selectedMapLayer: MapLayer = .radar
    @State private var isLoading = true
    @State private var alertRefreshToken = UUID()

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
                    .accessibilityLabel(String(localized: "Overview"))

                hourlyPage
                    .containerRelativeFrame(.vertical)
                    .accessibilityLabel(String(localized: "Hourly Forecast"))

                dailyPage
                    .containerRelativeFrame(.vertical)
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
        }
        .padding(.leading, Spacing.pageLeading)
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

        for location in locations {
            let desc = location.descriptor
            do {
                let weather = try await weatherService.fetchWeather(for: desc)
                weatherData[location.id] = weather
            } catch {
                // Silently fail per location — show cached or empty
            }
        }

        if let location = currentLocation {
            await refreshAlerts(for: location)
        }
        isLoading = false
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
