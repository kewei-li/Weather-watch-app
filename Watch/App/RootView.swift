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
            // Approximation of sunrise/sunset until solar calc lands with F6 data.
            let hour = Calendar.current.component(.hour, from: Date())
            resolvedScheme = (hour >= 7 && hour < 19) ? .light : .dark
        }
    }
}
