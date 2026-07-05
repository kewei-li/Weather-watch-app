import SwiftData
import SwiftUI

@main
struct WatchApp: App {
    private let container: ModelContainer

    init() {
        let schema = Schema([
            SavedLocation.self,
            UserPreferences.self,
        ])
        let config = ModelConfiguration(isStoredInMemoryOnly: false)
        container = try! ModelContainer(for: schema, configurations: [config])
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}
