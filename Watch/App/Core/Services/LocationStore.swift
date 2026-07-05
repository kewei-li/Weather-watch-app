import Foundation
import SwiftData

protocol LocationStoreProtocol: Sendable {
    func fetchLocations(context: ModelContext) -> [SavedLocation]
    func addLocation(_ location: SavedLocation, context: ModelContext) throws
    func deleteLocation(_ location: SavedLocation, context: ModelContext)
    func canAddLocation(context: ModelContext) -> Bool
    func moveLocation(from source: IndexSet, to destination: Int, in locations: inout [SavedLocation], context: ModelContext)
    func updateAlias(_ location: SavedLocation, alias: String?, context: ModelContext)
}

struct LocationStore: LocationStoreProtocol {
    func fetchLocations(context: ModelContext) -> [SavedLocation] {
        let descriptor = FetchDescriptor<SavedLocation>(
            predicate: #Predicate { !$0.isTombstoned },
            sortBy: [SortDescriptor(\.sortOrder)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    func addLocation(_ location: SavedLocation, context: ModelContext) throws {
        guard canAddLocation(context: context) else {
            throw LocationStoreError.locationLimitReached
        }

        let existing = fetchLocations(context: context)
        location.sortOrder = (existing.map(\.sortOrder).max() ?? -1) + 1
        context.insert(location)
        try context.save()
    }

    func deleteLocation(_ location: SavedLocation, context: ModelContext) {
        location.isTombstoned = true
        location.deletedAt = Date()
        location.updatedAt = Date()
        try? context.save()
    }

    func canAddLocation(context: ModelContext) -> Bool {
        let locations = fetchLocations(context: context)
        let customCount = locations.filter { !$0.isCurrentLocation }.count
        return customCount < Entitlements.maxFreeLocations
    }

    func moveLocation(
        from source: IndexSet,
        to destination: Int,
        in locations: inout [SavedLocation],
        context: ModelContext
    ) {
        locations.move(fromOffsets: source, toOffset: destination)
        for (index, location) in locations.enumerated() {
            location.sortOrder = index
            location.updatedAt = Date()
        }
        try? context.save()
    }

    func updateAlias(_ location: SavedLocation, alias: String?, context: ModelContext) {
        location.customAlias = alias
        location.updatedAt = Date()
        try? context.save()
    }
}

enum LocationStoreError: LocalizedError {
    case locationLimitReached

    var errorDescription: String? {
        switch self {
        case .locationLimitReached:
            return "Free version supports up to \(Entitlements.maxFreeLocations) locations"
        }
    }
}
