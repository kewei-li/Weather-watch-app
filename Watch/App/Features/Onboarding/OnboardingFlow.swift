import CoreLocation
import SwiftData
import SwiftUI
import UserNotifications

struct OnboardingFlow: View {
    @Environment(PreferencesManager.self) private var preferences
    @Environment(\.modelContext) private var modelContext
    @State private var step: OnboardingStep

    private let locationManager = AppLocationManager()
    private let locationStore = LocationStore()

    enum OnboardingStep: Int, CaseIterable {
        case welcome = 0
        case locationPermission
        case firstLocation
        case notificationPermission
        case unitConfirmation
        case complete
    }

    init() {
        _step = State(initialValue: .welcome)
    }

    var body: some View {
        TabView(selection: $step) {
            WelcomeStep(onContinue: { step = .locationPermission })
                .tag(OnboardingStep.welcome)

            LocationPermissionStep(
                locationManager: locationManager,
                onAuthorized: { coordinate in
                    await addCurrentLocation(coordinate)
                    step = .notificationPermission
                },
                onSkipped: { step = .firstLocation }
            )
            .tag(OnboardingStep.locationPermission)

            ManualLocationStep(
                onLocationAdded: { location in
                    do {
                        try locationStore.addLocation(location, context: modelContext)
                    } catch { }
                    step = .notificationPermission
                }
            )
            .tag(OnboardingStep.firstLocation)

            NotificationPermissionStep(
                onComplete: { step = .unitConfirmation }
            )
            .tag(OnboardingStep.notificationPermission)

            UnitConfirmationStep(
                onComplete: { step = .complete }
            )
            .tag(OnboardingStep.unitConfirmation)

            CompleteStep(onFinish: {
                preferences.onboardingCompleted = true
            })
            .tag(OnboardingStep.complete)
        }
        .tabViewStyle(.verticalPage)
    }

    private func addCurrentLocation(_ coordinate: CLLocationCoordinate2D) async {
        let geocoder = CLGeocoder()
        let clLocation = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let name: String
        if let placemarks = try? await geocoder.reverseGeocodeLocation(clLocation),
           let placemark = placemarks.first {
            name = placemark.locality ?? placemark.name ?? "Current Location"
        } else {
            name = "Current Location"
        }

        let location = SavedLocation(
            name: name,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            sortOrder: 0,
            isCurrentLocation: true
        )
        try? locationStore.addLocation(location, context: modelContext)
    }
}

// MARK: - Steps

struct WelcomeStep: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Spacer()

            Text("Weather")
                .typeScale(.title)
                .foregroundStyle(Palette.textPrimary)

            Text("Your day\u{2019}s weather, the moment you look.")
                .typeScale(.body)
                .foregroundStyle(Palette.textSecondary)
                // Let the value prop wrap to as many lines as it needs instead
                // of truncating with an ellipsis — a truncated first line reads
                // as "unfinished" on the very first screen.
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            Button("Get Started", action: onContinue)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(String(localized: "Get started with Weather setup"))
        }
        .padding(.horizontal, Spacing.pageLeading)
    }
}

struct LocationPermissionStep: View {
    let locationManager: AppLocationManager
    let onAuthorized: (CLLocationCoordinate2D) async -> Void
    let onSkipped: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("Your Location")
                .typeScale(.title)
                .foregroundStyle(Palette.textPrimary)

            Text("Weather uses your location for current conditions and severe weather alerts nearby.")
                .typeScale(.caption)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            Button("Allow Location") {
                Task {
                    let status = await locationManager.requestAuthorization()
                    if status == .authorizedWhenInUse || status == .authorizedAlways {
                        if let coordinate = try? await locationManager.currentLocation() {
                            await onAuthorized(coordinate)
                        } else {
                            onSkipped()
                        }
                    } else {
                        onSkipped()
                    }
                }
            }
            .frame(maxWidth: .infinity)

            Button("Skip") { onSkipped() }
                .font(.footnote)
                .foregroundStyle(Palette.textTertiary)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Spacing.pageLeading)
    }
}

struct ManualLocationStep: View {
    let onLocationAdded: (SavedLocation) -> Void
    @State private var searchText = ""
    @State private var results: [AddLocationView.SearchResult] = []

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("Add a City")
                .typeScale(.title)
                .foregroundStyle(Palette.textPrimary)

            TextField("Search city", text: $searchText)
                .textFieldStyle(.plain)

            List(results) { result in
                Button {
                    let location = SavedLocation(
                        name: result.name,
                        latitude: result.latitude,
                        longitude: result.longitude
                    )
                    onLocationAdded(location)
                } label: {
                    Text(result.name)
                        .typeScale(.body)
                        .foregroundStyle(Palette.textPrimary)
                }
            }
            .listStyle(.plain)
        }
        .padding(.horizontal, Spacing.pageLeading)
        .onChange(of: searchText) {
            Task { await search() }
        }
    }

    private func search() async {
        guard searchText.count >= 2 else {
            results = []
            return
        }
        let geocoder = CLGeocoder()
        if let placemarks = try? await geocoder.geocodeAddressString(searchText) {
            results = placemarks.compactMap { pm in
                guard let loc = pm.location else { return nil }
                return AddLocationView.SearchResult(
                    name: pm.locality ?? pm.name ?? searchText,
                    subtitle: [pm.administrativeArea, pm.country].compactMap { $0 }.joined(separator: ", "),
                    latitude: loc.coordinate.latitude,
                    longitude: loc.coordinate.longitude
                )
            }
        }
    }
}

struct NotificationPermissionStep: View {
    let onComplete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("Stay Alert")
                .typeScale(.title)
                .foregroundStyle(Palette.textPrimary)

            Text("Get notified about severe weather warnings and nearby lightning from the National Weather Service.")
                .typeScale(.caption)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            Button("Enable Notifications") {
                Task {
                    let center = UNUserNotificationCenter.current()
                    _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
                    onComplete()
                }
            }
            .frame(maxWidth: .infinity)

            Button("Not Now") { onComplete() }
                .font(.footnote)
                .foregroundStyle(Palette.textTertiary)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Spacing.pageLeading)
    }
}

struct UnitConfirmationStep: View {
    let onComplete: () -> Void
    @Environment(PreferencesManager.self) private var preferences

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("Units")
                .typeScale(.title)
                .foregroundStyle(Palette.textPrimary)

            Picker("Temperature", selection: Bindable(preferences).temperatureUnit) {
                Text("System").tag(TemperatureUnit.system)
                Text("\u{00B0}F").tag(TemperatureUnit.fahrenheit)
                Text("\u{00B0}C").tag(TemperatureUnit.celsius)
            }

            Picker("Wind", selection: Bindable(preferences).windSpeedUnit) {
                Text("System").tag(WindSpeedUnit.system)
                Text("mph").tag(WindSpeedUnit.mph)
                Text("km/h").tag(WindSpeedUnit.kmh)
            }

            Spacer()

            Button("Continue", action: onComplete)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, Spacing.pageLeading)
    }
}

struct CompleteStep: View {
    let onFinish: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Spacer()

            Text("You\u{2019}re all set")
                .typeScale(.title)
                .foregroundStyle(Palette.textPrimary)

            Text("Turn the Digital Crown to explore hourly and daily forecasts.")
                .typeScale(.caption)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("Swipe left or right to switch cities.")
                .typeScale(.caption)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            Button("Start", action: onFinish)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(String(localized: "Start using Weather"))
        }
        .padding(.horizontal, Spacing.pageLeading)
    }
}
