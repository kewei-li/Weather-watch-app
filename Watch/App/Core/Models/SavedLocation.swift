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
    var isDeleted: Bool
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
        self.isDeleted = false
        self.deletedAt = nil
    }
}
