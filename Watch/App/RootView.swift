import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @State private var preferencesManager: PreferencesManager?
    @State private var syncCoordinator = SyncCoordinator()
    @State private var resolvedScheme: ColorScheme = .dark

    var body: some View {
        #if DEBUG
        if let screen = DebugScreen.requested {
            DebugScreenHost(screen: screen)
        } else {
            mainContent
        }
        #else
        mainContent
        #endif
    }

    private var mainContent: some View {
        Group {
            if let manager = preferencesManager {
                if manager.onboardingCompleted {
                    ContentView()
                        .environment(manager)
                        .environment(syncCoordinator)
                } else {
                    OnboardingFlow()
                        .environment(manager)
                        .environment(syncCoordinator)
                }
            } else {
                ProgressView()
            }
        }
        // AOD always renders dark regardless of chosen theme (PRD F7).
        .environment(\.colorScheme, isLuminanceReduced ? .dark : resolvedScheme)
        .task {
            let manager = PreferencesManager(context: modelContext)

            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-skipOnboarding") {
                if !manager.onboardingCompleted {
                    manager.onboardingCompleted = true
                    SampleData.seed(context: modelContext)
                }
            }
            #endif

            preferencesManager = manager
            resolveTheme()
            syncCoordinator.start(context: modelContext)
        }
        .onChange(of: scenePhase) { _, phase in
            // "Auto" theme applies only on foreground entry — no mid-use flips (WCAG 3.2.2).
            if phase == .active {
                resolveTheme()
            }
        }
        .onChange(of: preferencesManager?.theme) {
            resolveTheme()
        }
    }

    private func resolveTheme() {
        guard let manager = preferencesManager else { return }
        switch manager.theme {
        case .dark:
            resolvedScheme = .dark
        case .light:
            resolvedScheme = .light
        case .auto:
            resolvedScheme = autoScheme(for: manager.preferences)
        }
    }

    /// Resolves the "auto" theme from the current location's real sunrise and
    /// sunset (PRD F7): light while the sun is up, dark otherwise. Only invoked
    /// on foreground entry, so the day/night flip never happens mid-use.
    private func autoScheme(for preferences: UserPreferences) -> ColorScheme {
        let now = Date()
        if let location = currentLocation(preferences: preferences),
           let sun = SolarCalculator.sunTimes(
               latitude: location.latitude,
               longitude: location.longitude,
               date: now
           ) {
            return (now >= sun.sunrise && now < sun.sunset) ? .light : .dark
        }
        // Documented fallback: a fixed 7–19 hour heuristic used when there is no
        // saved location yet, or when the sun never crosses the horizon (polar
        // day/night, where SolarCalculator returns nil).
        let hour = Calendar.current.component(.hour, from: now)
        return (hour >= 7 && hour < 19) ? .light : .dark
    }

    /// The location whose weather the watch is currently showing: the
    /// last-viewed location if it still exists, otherwise the first non-deleted
    /// saved location by sort order.
    private func currentLocation(preferences: UserPreferences) -> SavedLocation? {
        let descriptor = FetchDescriptor<SavedLocation>(
            predicate: #Predicate { !$0.isTombstoned },
            sortBy: [SortDescriptor(\.sortOrder)]
        )
        guard let locations = try? modelContext.fetch(descriptor),
              !locations.isEmpty else {
            return nil
        }
        if let lastId = preferences.lastViewedLocationId,
           let match = locations.first(where: { $0.id == lastId }) {
            return match
        }
        return locations.first
    }
}
