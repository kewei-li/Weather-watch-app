import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var preferencesManager: PreferencesManager?

    var body: some View {
        Group {
            if let manager = preferencesManager {
                if manager.onboardingCompleted {
                    ContentView()
                        .environment(manager)
                } else {
                    OnboardingFlow()
                        .environment(manager)
                }
            } else {
                ProgressView()
            }
        }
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
        }
    }
}
