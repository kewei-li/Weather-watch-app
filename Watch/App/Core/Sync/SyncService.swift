import Foundation
import SwiftData

// MARK: - F1 SyncService (PRD §6.1)
//
// The ONLY home of sync conflict resolution (CLAUDE.md hard rule). Views,
// stores, and models must never resolve conflicts themselves — they hand
// value-type payloads to this actor and apply the merged result via
// `SyncApplier` on the main actor.

/// Deterministic, field-level Last-Write-Wins merge engine with delete
/// tombstones (PRD §6.1 rule 4).
///
/// Merge rules, in precedence order:
/// 1. **Delete beats edit** — if either side carries a tombstone for a
///    location id, the merged record is deleted, keeping the *earliest*
///    `deletedAt`.
/// 2. **Field-level LWW** — for every `FieldStamp`, the later `updatedAt`
///    wins, independently per field.
/// 3. **Tie rule** — when two stamps carry *exactly* equal timestamps, the
///    field from the payload whose `deviceID` is lexicographically GREATER
///    wins. Both devices evaluate the same comparison on the same two
///    deviceIDs, so the outcome is deterministic and symmetric: running
///    `merge(local: A, remote: B)` on one device and `merge(local: B,
///    remote: A)` on the other converges to identical content.
///
/// The merge functions are `nonisolated` because they are pure — they touch
/// no actor state, which is what makes them deterministic and directly
/// testable. The actor exists as the future home of sync orchestration state
/// (retry backoff, last-sync bookkeeping).
actor SyncService {
    /// Tombstones are retained for 30 days (PRD §6.1 rule 4) so that devices
    /// offline for up to a month still observe deletions instead of
    /// resurrecting locations from a stale snapshot.
    static let tombstoneRetentionDays = 30

    init() {}

    // MARK: Merge

    /// Pure, deterministic merge of two full-state payloads.
    ///
    /// The result carries the union of both location lists (matched by `id`),
    /// with conflicts resolved per the rules documented on the type. Payload
    /// metadata is local-centric: `deviceID` is `local.deviceID` and `sentAt`
    /// is the later of the two — content (locations + preferences) is what is
    /// guaranteed symmetric.
    nonisolated func merge(local: SyncPayload, remote: SyncPayload) -> SyncPayload {
        SyncPayload(
            deviceID: local.deviceID,
            sentAt: max(local.sentAt, remote.sentAt),
            locations: mergeLocations(
                local: local.locations,
                localDeviceID: local.deviceID,
                remote: remote.locations,
                remoteDeviceID: remote.deviceID
            ),
            preferences: mergePreferences(
                local: local.preferences,
                localDeviceID: local.deviceID,
                remote: remote.preferences,
                remoteDeviceID: remote.deviceID
            )
        )
    }

    /// Removes tombstones deleted more than 30 days before `now`.
    ///
    /// Boundary semantics: strictly *older than* 30 days is purged. A record
    /// deleted exactly 29 days ago is retained; 31 days ago is purged; the
    /// exact 30-day boundary is retained. Live records and tombstones without
    /// a `deletedAt` (nothing to age against) are always kept.
    nonisolated func purgeTombstones(_ locations: [LocationRecord], now: Date) -> [LocationRecord] {
        let retention = TimeInterval(Self.tombstoneRetentionDays) * 24 * 60 * 60
        return locations.filter { record in
            guard record.isDeleted, let deletedAt = record.deletedAt else { return true }
            return now.timeIntervalSince(deletedAt) <= retention
        }
    }

    // MARK: Private helpers (pure)

    private nonisolated func mergeLocations(
        local: [LocationRecord],
        localDeviceID: String,
        remote: [LocationRecord],
        remoteDeviceID: String
    ) -> [LocationRecord] {
        let localByID = Dictionary(local.map { ($0.id, $0) }) { first, _ in first }
        let remoteByID = Dictionary(remote.map { ($0.id, $0) }) { first, _ in first }
        let allIDs = Set(localByID.keys).union(remoteByID.keys)

        let merged = allIDs.compactMap { id -> LocationRecord? in
            let localRecord = localByID[id]
            let remoteRecord = remoteByID[id]
            if let localRecord, let remoteRecord {
                return mergeRecord(
                    local: localRecord,
                    localDeviceID: localDeviceID,
                    remote: remoteRecord,
                    remoteDeviceID: remoteDeviceID
                )
            }
            // Present on exactly one side: carry it over unchanged (union).
            return localRecord ?? remoteRecord
        }
        // Deterministic output order regardless of dictionary iteration order.
        return merged.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    private nonisolated func mergeRecord(
        local: LocationRecord,
        localDeviceID: String,
        remote: LocationRecord,
        remoteDeviceID: String
    ) -> LocationRecord {
        // Immutable facts must be identical on both sides (same id ⇒ same
        // creation event). Pick them from the greater-deviceID side so the
        // choice is symmetric even if the sides ever diverged.
        let base = localDeviceID > remoteDeviceID ? local : remote

        // Delete beats edit: a tombstone on either side wins outright, and the
        // earliest deletion time is kept (PRD §6.1 rule 4).
        let isDeleted = local.isDeleted || remote.isDeleted
        let deletedAt: Date?
        switch (local.deletedAt, remote.deletedAt) {
        case let (l?, r?): deletedAt = min(l, r)
        case let (l?, nil): deletedAt = l
        case let (nil, r?): deletedAt = r
        case (nil, nil): deletedAt = nil
        }

        return LocationRecord(
            id: base.id,
            latitude: base.latitude,
            longitude: base.longitude,
            isCurrentLocation: base.isCurrentLocation,
            name: resolve(local.name, localDeviceID, remote.name, remoteDeviceID),
            customAlias: resolve(local.customAlias, localDeviceID, remote.customAlias, remoteDeviceID),
            sortOrder: resolve(local.sortOrder, localDeviceID, remote.sortOrder, remoteDeviceID),
            isDeleted: isDeleted,
            deletedAt: deletedAt,
            originDeviceID: base.originDeviceID
        )
    }

    private nonisolated func mergePreferences(
        local: PreferencesRecord,
        localDeviceID: String,
        remote: PreferencesRecord,
        remoteDeviceID: String
    ) -> PreferencesRecord {
        PreferencesRecord(
            temperatureUnitRaw: resolve(local.temperatureUnitRaw, localDeviceID, remote.temperatureUnitRaw, remoteDeviceID),
            windSpeedUnitRaw: resolve(local.windSpeedUnitRaw, localDeviceID, remote.windSpeedUnitRaw, remoteDeviceID),
            themeRaw: resolve(local.themeRaw, localDeviceID, remote.themeRaw, remoteDeviceID),
            lightningRadiusMiles: resolve(local.lightningRadiusMiles, localDeviceID, remote.lightningRadiusMiles, remoteDeviceID),
            onboardingCompleted: resolve(local.onboardingCompleted, localDeviceID, remote.onboardingCompleted, remoteDeviceID),
            lastViewedLocationId: resolve(local.lastViewedLocationId, localDeviceID, remote.lastViewedLocationId, remoteDeviceID)
        )
    }

    /// Field-level LWW with the deterministic deviceID tie rule.
    ///
    /// - Later `updatedAt` wins.
    /// - Exact timestamp tie: the stamp belonging to the payload with the
    ///   lexicographically GREATER `deviceID` wins. Because both devices
    ///   compare the same pair of deviceIDs, the winner is identical no matter
    ///   which side runs the merge (symmetric outcome). Equal deviceIDs can
    ///   only mean both stamps came from the same device, where an exact-tie
    ///   implies the same write; the local stamp is kept.
    private nonisolated func resolve<Value>(
        _ local: FieldStamp<Value>,
        _ localDeviceID: String,
        _ remote: FieldStamp<Value>,
        _ remoteDeviceID: String
    ) -> FieldStamp<Value> {
        if local.updatedAt != remote.updatedAt {
            return local.updatedAt > remote.updatedAt ? local : remote
        }
        return localDeviceID >= remoteDeviceID ? local : remote
    }
}

// MARK: - SyncApplier

/// Bridges SwiftData models to the value-type sync payloads and back.
///
/// Lives on the MainActor because `ModelContext` is not Sendable and all app
/// model mutation happens on the main actor; `SyncService` (the actor) only
/// ever sees the Sendable value types produced here.
///
/// Timestamp granularity note: `SavedLocation` / `UserPreferences` track a
/// single `updatedAt` per row, so a snapshot stamps every field of a record
/// with that row-level timestamp. Field-level LWW still holds across devices
/// because each device stamps only the fields it actually persisted.
@MainActor
struct SyncApplier {
    /// Stable identifier for this device, used as payload `deviceID` and as
    /// `originDeviceID` on records first seen on this device.
    let deviceID: String

    init(deviceID: String) {
        self.deviceID = deviceID
    }

    // MARK: Snapshot (models → payload)

    /// Snapshots the full local state — including live tombstones — into a
    /// `SyncPayload` ready to be merged or sent.
    func snapshot(context: ModelContext, now: Date = Date()) throws -> SyncPayload {
        let models = try context.fetch(FetchDescriptor<SavedLocation>())
        let records = models
            .map { model in
                LocationRecord(
                    id: model.id,
                    latitude: model.latitude,
                    longitude: model.longitude,
                    isCurrentLocation: model.isCurrentLocation,
                    name: FieldStamp(value: model.name, updatedAt: model.updatedAt),
                    customAlias: FieldStamp(value: model.customAlias, updatedAt: model.updatedAt),
                    sortOrder: FieldStamp(value: model.sortOrder, updatedAt: model.updatedAt),
                    isDeleted: model.isTombstoned,
                    deletedAt: model.deletedAt,
                    originDeviceID: deviceID
                )
            }
            .sorted { $0.id.uuidString < $1.id.uuidString }

        let preferences = try fetchOrCreatePreferences(context: context)
        let stampedAt = preferences.updatedAt
        let preferencesRecord = PreferencesRecord(
            temperatureUnitRaw: FieldStamp(value: preferences.temperatureUnitRaw, updatedAt: stampedAt),
            windSpeedUnitRaw: FieldStamp(value: preferences.windSpeedUnitRaw, updatedAt: stampedAt),
            themeRaw: FieldStamp(value: preferences.themeRaw, updatedAt: stampedAt),
            lightningRadiusMiles: FieldStamp(value: preferences.lightningRadiusMiles, updatedAt: stampedAt),
            onboardingCompleted: FieldStamp(value: preferences.onboardingCompleted, updatedAt: stampedAt),
            lastViewedLocationId: FieldStamp(value: preferences.lastViewedLocationId, updatedAt: stampedAt)
        )

        return SyncPayload(
            deviceID: deviceID,
            sentAt: now,
            locations: records,
            preferences: preferencesRecord
        )
    }

    // MARK: Apply (merged payload → models)

    /// Applies a merged payload back onto the local store: creates missing
    /// locations, updates existing ones, writes tombstones, hard-deletes
    /// local tombstones that were purged out of the payload, and updates
    /// preference fields. Saves the context once at the end.
    func apply(_ payload: SyncPayload, context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<SavedLocation>())
        let existingByID = Dictionary(existing.map { ($0.id, $0) }) { first, _ in first }
        let payloadIDs = Set(payload.locations.map(\.id))

        for record in payload.locations {
            let latestStamp = max(
                record.name.updatedAt,
                record.customAlias.updatedAt,
                record.sortOrder.updatedAt
            )
            if let model = existingByID[record.id] {
                model.name = record.name.value
                model.customAlias = record.customAlias.value
                model.sortOrder = record.sortOrder.value
                model.isTombstoned = record.isDeleted
                model.deletedAt = record.deletedAt
                model.updatedAt = latestStamp
            } else {
                // Unknown id: materialize it — including tombstones, so a
                // remote deletion of a location this device never saw is
                // remembered and cannot be resurrected by a later snapshot.
                let model = SavedLocation(
                    id: record.id,
                    name: record.name.value,
                    latitude: record.latitude,
                    longitude: record.longitude,
                    sortOrder: record.sortOrder.value,
                    customAlias: record.customAlias.value,
                    isCurrentLocation: record.isCurrentLocation
                )
                model.isTombstoned = record.isDeleted
                model.deletedAt = record.deletedAt
                model.updatedAt = latestStamp
                context.insert(model)
            }
        }

        // Local tombstones absent from the merged payload were purged past the
        // 30-day retention window — remove the rows for good. Live local rows
        // absent from the payload are left untouched (they simply have not
        // been synced out yet and will ride the next snapshot).
        for model in existing where !payloadIDs.contains(model.id) && model.isTombstoned {
            context.delete(model)
        }

        let preferences = try fetchOrCreatePreferences(context: context)
        let record = payload.preferences
        preferences.temperatureUnitRaw = record.temperatureUnitRaw.value
        preferences.windSpeedUnitRaw = record.windSpeedUnitRaw.value
        preferences.themeRaw = record.themeRaw.value
        preferences.lightningRadiusMiles = record.lightningRadiusMiles.value
        preferences.onboardingCompleted = record.onboardingCompleted.value
        preferences.lastViewedLocationId = record.lastViewedLocationId.value
        preferences.updatedAt = max(
            record.temperatureUnitRaw.updatedAt,
            record.windSpeedUnitRaw.updatedAt,
            record.themeRaw.updatedAt,
            record.lightningRadiusMiles.updatedAt,
            record.onboardingCompleted.updatedAt,
            record.lastViewedLocationId.updatedAt
        )

        try context.save()
    }

    // MARK: Private

    private func fetchOrCreatePreferences(context: ModelContext) throws -> UserPreferences {
        let descriptor = FetchDescriptor<UserPreferences>()
        if let existing = try context.fetch(descriptor).first {
            return existing
        }
        let preferences = UserPreferences()
        context.insert(preferences)
        return preferences
    }
}
