import Foundation
import SwiftData

@Model
final class SavedLocation {
    @Attribute(.unique) var id: UUID
    var name: String
    var latitude: Double
    var longitude: Double
    var sortOrder: Int
    var customAlias: String?
    var isCurrentLocation: Bool
    var createdAt: Date
    var updatedAt: Date
    // Named to avoid SwiftData's reserved PersistentModel.isDeleted: a stored
    // property called `isDeleted` persists writes but reads back the framework's
    // context-deletion flag (always false), silently breaking tombstones.
    var isTombstoned: Bool
    var deletedAt: Date?

    var displayName: String {
        customAlias ?? name
    }

    init(
        id: UUID = UUID(),
        name: String,
        latitude: Double,
        longitude: Double,
        sortOrder: Int = 0,
        customAlias: String? = nil,
        isCurrentLocation: Bool = false
    ) {
        self.id = id
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.sortOrder = sortOrder
        self.customAlias = customAlias
        self.isCurrentLocation = isCurrentLocation
        self.createdAt = Date()
        self.updatedAt = Date()
        self.isTombstoned = false
        self.deletedAt = nil
    }
}
