import Foundation

// MARK: - F1 Sync wire models (PRD §6.1 / §8)
//
// Codable + Sendable value types exchanged between the watch and the (future)
// iPhone app over WatchConnectivity, with CloudKit as the offline fallback.
// Conflict resolution over these types lives exclusively in `SyncService`
// (CLAUDE.md hard rule) — these models carry data and timestamps only.

/// A single mutable field paired with the wall-clock time of its last write.
///
/// Field-level Last-Write-Wins (PRD §6.1 rule 4) compares `updatedAt` per
/// field rather than per record, so a rename on device A and a re-sort on
/// device B of the same location both survive a merge.
struct FieldStamp<Value: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {
    var value: Value
    var updatedAt: Date

    init(value: Value, updatedAt: Date) {
        self.value = value
        self.updatedAt = updatedAt
    }
}

/// Wire representation of one saved location (mirrors the `SavedLocation`
/// SwiftData model).
///
/// - Immutable facts (`id`, `latitude`, `longitude`, `isCurrentLocation`) are
///   fixed at creation and never merged field-by-field.
/// - Mutable fields (`name`, `customAlias`, `sortOrder`) are individually
///   stamped for field-level LWW.
/// - Deletion is a tombstone (`isDeleted` + `deletedAt`) retained for 30 days
///   so that "delete beats edit" holds across offline gaps (PRD §6.1 rule 4).
struct LocationRecord: Codable, Sendable, Equatable, Identifiable {
    // Immutable facts.
    let id: UUID
    let latitude: Double
    let longitude: Double
    let isCurrentLocation: Bool

    // Field-level stamped mutable fields.
    var name: FieldStamp<String>
    var customAlias: FieldStamp<String?>
    var sortOrder: FieldStamp<Int>

    // Tombstone.
    var isDeleted: Bool
    var deletedAt: Date?

    /// Identifier of the device that created this record (diagnostics only —
    /// merge tie-breaking uses the enclosing payload's `deviceID`).
    var originDeviceID: String

    init(
        id: UUID,
        latitude: Double,
        longitude: Double,
        isCurrentLocation: Bool,
        name: FieldStamp<String>,
        customAlias: FieldStamp<String?>,
        sortOrder: FieldStamp<Int>,
        isDeleted: Bool = false,
        deletedAt: Date? = nil,
        originDeviceID: String
    ) {
        self.id = id
        self.latitude = latitude
        self.longitude = longitude
        self.isCurrentLocation = isCurrentLocation
        self.name = name
        self.customAlias = customAlias
        self.sortOrder = sortOrder
        self.isDeleted = isDeleted
        self.deletedAt = deletedAt
        self.originDeviceID = originDeviceID
    }
}

/// Wire representation of user preferences (mirrors the `UserPreferences`
/// SwiftData model), every synced field individually stamped for LWW.
///
/// Sync scope per PRD §6.1 rule 1: units, theme, lightning radius, onboarding
/// completion, and the last viewed location (horizontal city paging depends on
/// it, PRD §3).
struct PreferencesRecord: Codable, Sendable, Equatable {
    var temperatureUnitRaw: FieldStamp<String>
    var windSpeedUnitRaw: FieldStamp<String>
    var themeRaw: FieldStamp<String>
    var lightningRadiusMiles: FieldStamp<Int>
    var onboardingCompleted: FieldStamp<Bool>
    var lastViewedLocationId: FieldStamp<UUID?>

    init(
        temperatureUnitRaw: FieldStamp<String>,
        windSpeedUnitRaw: FieldStamp<String>,
        themeRaw: FieldStamp<String>,
        lightningRadiusMiles: FieldStamp<Int>,
        onboardingCompleted: FieldStamp<Bool>,
        lastViewedLocationId: FieldStamp<UUID?>
    ) {
        self.temperatureUnitRaw = temperatureUnitRaw
        self.windSpeedUnitRaw = windSpeedUnitRaw
        self.themeRaw = themeRaw
        self.lightningRadiusMiles = lightningRadiusMiles
        self.onboardingCompleted = onboardingCompleted
        self.lastViewedLocationId = lastViewedLocationId
    }
}

/// A full state snapshot exchanged between devices.
///
/// Snapshots (not deltas) are exchanged via `updateApplicationContext`, so a
/// payload always carries the complete location list (including live
/// tombstones) plus preferences. `deviceID` identifies the sender and is the
/// deterministic tie-breaker when field timestamps are exactly equal.
struct SyncPayload: Codable, Sendable, Equatable {
    var deviceID: String
    var sentAt: Date
    var locations: [LocationRecord]
    var preferences: PreferencesRecord

    init(
        deviceID: String,
        sentAt: Date,
        locations: [LocationRecord],
        preferences: PreferencesRecord
    ) {
        self.deviceID = deviceID
        self.sentAt = sentAt
        self.locations = locations
        self.preferences = preferences
    }
}
