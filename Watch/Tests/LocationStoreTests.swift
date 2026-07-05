import Foundation
import SwiftData
import Testing
@testable import Watch

@Suite("LocationStore Tests")
struct LocationStoreTests {
    let store = LocationStore()

    private func makeContext() throws -> ModelContext {
        let schema = Schema([SavedLocation.self, UserPreferences.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        return ModelContext(container)
    }

    @Test("Can add location within limit")
    func addLocationWithinLimit() throws {
        let context = try makeContext()
        let location = SavedLocation(name: "Seattle", latitude: 47.6, longitude: -122.3)

        try store.addLocation(location, context: context)

        let fetched = store.fetchLocations(context: context)
        #expect(fetched.count == 1)
        #expect(fetched.first?.name == "Seattle")
    }

    @Test("Enforces 10-location free limit")
    func locationLimitEnforced() throws {
        let context = try makeContext()

        for i in 0..<10 {
            let location = SavedLocation(name: "City \(i)", latitude: Double(i), longitude: Double(i))
            try store.addLocation(location, context: context)
        }

        let extraLocation = SavedLocation(name: "City 11", latitude: 11, longitude: 11)
        #expect(throws: LocationStoreError.self) {
            try store.addLocation(extraLocation, context: context)
        }
    }

    @Test("Current location does not count toward limit")
    func currentLocationExcludedFromLimit() throws {
        let context = try makeContext()
        let current = SavedLocation(
            name: "Current",
            latitude: 0,
            longitude: 0,
            isCurrentLocation: true
        )
        try store.addLocation(current, context: context)

        for i in 0..<10 {
            let location = SavedLocation(name: "City \(i)", latitude: Double(i), longitude: Double(i))
            try store.addLocation(location, context: context)
        }

        #expect(store.fetchLocations(context: context).count == 11)
    }

    @Test("Delete marks location as deleted")
    func softDelete() throws {
        let context = try makeContext()
        let location = SavedLocation(name: "Delete Me", latitude: 0, longitude: 0)
        try store.addLocation(location, context: context)

        store.deleteLocation(location, context: context)

        let fetched = store.fetchLocations(context: context)
        #expect(fetched.isEmpty)
    }

    @Test("Sort order is maintained")
    func sortOrder() throws {
        let context = try makeContext()
        for i in 0..<3 {
            let location = SavedLocation(name: "City \(i)", latitude: Double(i), longitude: Double(i))
            try store.addLocation(location, context: context)
        }

        let fetched = store.fetchLocations(context: context)
        #expect(fetched[0].name == "City 0")
        #expect(fetched[1].name == "City 1")
        #expect(fetched[2].name == "City 2")
    }

    @Test("Alias update works")
    func updateAlias() throws {
        let context = try makeContext()
        let location = SavedLocation(name: "New York", latitude: 40.7, longitude: -74.0)
        try store.addLocation(location, context: context)

        store.updateAlias(location, alias: "Home", context: context)

        #expect(location.displayName == "Home")
    }
}
