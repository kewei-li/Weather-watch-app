import Foundation
import SwiftData
import Testing
@testable import Watch

@Suite("SyncService Tests")
struct SyncServiceTests {
    let service = SyncService()

    // MARK: - Fixtures

    private static let day: TimeInterval = 24 * 60 * 60
    private static let t0 = Date(timeIntervalSince1970: 1_750_000_000)
    private static let t1 = Date(timeIntervalSince1970: 1_750_000_100)
    private static let t2 = Date(timeIntervalSince1970: 1_750_000_200)
    private static let t3 = Date(timeIntervalSince1970: 1_750_000_300)

    private static let seattleID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!

    private static func makeRecord(
        id: UUID = seattleID,
        name: String = "Seattle",
        nameAt: Date = t0,
        alias: String? = nil,
        aliasAt: Date = t0,
        sortOrder: Int = 0,
        sortOrderAt: Date = t0,
        isDeleted: Bool = false,
        deletedAt: Date? = nil,
        origin: String = "device-A"
    ) -> LocationRecord {
        LocationRecord(
            id: id,
            latitude: 47.6,
            longitude: -122.3,
            isCurrentLocation: false,
            name: FieldStamp(value: name, updatedAt: nameAt),
            customAlias: FieldStamp(value: alias, updatedAt: aliasAt),
            sortOrder: FieldStamp(value: sortOrder, updatedAt: sortOrderAt),
            isDeleted: isDeleted,
            deletedAt: deletedAt,
            originDeviceID: origin
        )
    }

    private static func makePreferences(
        temperatureUnitRaw: String = "system",
        temperatureAt: Date = t0,
        themeRaw: String = "dark",
        themeAt: Date = t0
    ) -> PreferencesRecord {
        PreferencesRecord(
            temperatureUnitRaw: FieldStamp(value: temperatureUnitRaw, updatedAt: temperatureAt),
            windSpeedUnitRaw: FieldStamp(value: "system", updatedAt: t0),
            themeRaw: FieldStamp(value: themeRaw, updatedAt: themeAt),
            lightningRadiusMiles: FieldStamp(value: 20, updatedAt: t0),
            onboardingCompleted: FieldStamp(value: true, updatedAt: t0),
            lastViewedLocationId: FieldStamp(value: nil, updatedAt: t0)
        )
    }

    private static func makePayload(
        deviceID: String,
        locations: [LocationRecord],
        preferences: PreferencesRecord = makePreferences()
    ) -> SyncPayload {
        SyncPayload(deviceID: deviceID, sentAt: t0, locations: locations, preferences: preferences)
    }

    // MARK: - Field-level LWW

    @Test("Rename on A and re-sort on B both survive the merge")
    func perFieldLastWriteWins() {
        // Device A renamed the location at t2; its sortOrder is stale (t0).
        let recordA = Self.makeRecord(name: "Emerald City", nameAt: Self.t2, sortOrder: 0, sortOrderAt: Self.t0)
        // Device B re-sorted the same location at t3; its name is stale (t0).
        let recordB = Self.makeRecord(name: "Seattle", nameAt: Self.t0, sortOrder: 4, sortOrderAt: Self.t3)

        let merged = service.merge(
            local: Self.makePayload(deviceID: "device-A", locations: [recordA]),
            remote: Self.makePayload(deviceID: "device-B", locations: [recordB])
        )

        #expect(merged.locations.count == 1)
        let record = merged.locations[0]
        #expect(record.name.value == "Emerald City")
        #expect(record.name.updatedAt == Self.t2)
        #expect(record.sortOrder.value == 4)
        #expect(record.sortOrder.updatedAt == Self.t3)
    }

    // MARK: - Deletion beats edit

    @Test("Deletion at t1 beats an edit at t2, keeping the earliest deletedAt")
    func deletionBeatsLaterEdit() {
        let deletedOnA = Self.makeRecord(isDeleted: true, deletedAt: Self.t1)
        let editedOnB = Self.makeRecord(name: "Seattle Downtown", nameAt: Self.t2)

        let merged = service.merge(
            local: Self.makePayload(deviceID: "device-A", locations: [deletedOnA]),
            remote: Self.makePayload(deviceID: "device-B", locations: [editedOnB])
        )

        #expect(merged.locations.count == 1)
        let record = merged.locations[0]
        #expect(record.isDeleted)
        #expect(record.deletedAt == Self.t1)
    }

    @Test("Both sides deleted keeps the earliest deletedAt")
    func earliestDeletionTimestampWins() {
        let deletedLateOnA = Self.makeRecord(isDeleted: true, deletedAt: Self.t3)
        let deletedEarlyOnB = Self.makeRecord(isDeleted: true, deletedAt: Self.t1)

        let merged = service.merge(
            local: Self.makePayload(deviceID: "device-A", locations: [deletedLateOnA]),
            remote: Self.makePayload(deviceID: "device-B", locations: [deletedEarlyOnB])
        )

        #expect(merged.locations[0].isDeleted)
        #expect(merged.locations[0].deletedAt == Self.t1)
    }

    // MARK: - Tie rule

    @Test("Exact timestamp tie resolves to the lexicographically greater deviceID, symmetrically")
    func equalTimestampsTieBreakOnDeviceID() {
        // Same field written on both devices at the exact same instant.
        let recordA = Self.makeRecord(name: "Written On A", nameAt: Self.t1)
        let recordB = Self.makeRecord(name: "Written On B", nameAt: Self.t1)
        let prefsA = Self.makePreferences(themeRaw: "dark", themeAt: Self.t1)
        let prefsB = Self.makePreferences(themeRaw: "light", themeAt: Self.t1)

        let payloadA = Self.makePayload(deviceID: "device-A", locations: [recordA], preferences: prefsA)
        let payloadB = Self.makePayload(deviceID: "device-B", locations: [recordB], preferences: prefsB)

        let mergedOnA = service.merge(local: payloadA, remote: payloadB)
        let mergedOnB = service.merge(local: payloadB, remote: payloadA)

        // "device-B" > "device-A" lexicographically, so B's writes win the tie.
        #expect(mergedOnA.locations[0].name.value == "Written On B")
        #expect(mergedOnA.preferences.themeRaw.value == "light")

        // Symmetric outcome: both devices converge to identical content
        // (payload metadata — deviceID / sentAt — is allowed to differ).
        #expect(mergedOnA.locations == mergedOnB.locations)
        #expect(mergedOnA.preferences == mergedOnB.preferences)
    }

    // MARK: - Tombstone retention

    @Test("Tombstone purged at 31 days, retained at 29 days")
    func tombstoneRetentionWindow() {
        let now = Self.t3
        let purgeable = Self.makeRecord(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            isDeleted: true,
            deletedAt: now.addingTimeInterval(-31 * Self.day)
        )
        let retained = Self.makeRecord(
            id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            isDeleted: true,
            deletedAt: now.addingTimeInterval(-29 * Self.day)
        )
        let live = Self.makeRecord()

        let result = service.purgeTombstones([purgeable, retained, live], now: now)

        let ids = Set(result.map(\.id))
        #expect(!ids.contains(purgeable.id))
        #expect(ids.contains(retained.id))
        #expect(ids.contains(live.id))
    }

    // MARK: - Preferences merge

    @Test("Unit change on A and theme change on B both survive")
    func preferencesFieldLevelMerge() {
        // Device A switched temperature unit at t3; theme untouched (t0).
        let prefsA = Self.makePreferences(
            temperatureUnitRaw: "fahrenheit", temperatureAt: Self.t3,
            themeRaw: "dark", themeAt: Self.t0
        )
        // Device B switched theme at t2; unit untouched (t0).
        let prefsB = Self.makePreferences(
            temperatureUnitRaw: "system", temperatureAt: Self.t0,
            themeRaw: "light", themeAt: Self.t2
        )

        let merged = service.merge(
            local: Self.makePayload(deviceID: "device-A", locations: [], preferences: prefsA),
            remote: Self.makePayload(deviceID: "device-B", locations: [], preferences: prefsB)
        )

        #expect(merged.preferences.temperatureUnitRaw.value == "fahrenheit")
        #expect(merged.preferences.themeRaw.value == "light")
    }

    // MARK: - Union semantics

    @Test("Locations unique to either side are carried into the merge")
    func unionOfLocations() {
        let onlyOnA = Self.makeRecord(id: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!)
        let onlyOnB = Self.makeRecord(id: UUID(uuidString: "55555555-5555-5555-5555-555555555555")!)

        let merged = service.merge(
            local: Self.makePayload(deviceID: "device-A", locations: [onlyOnA]),
            remote: Self.makePayload(deviceID: "device-B", locations: [onlyOnB])
        )

        #expect(Set(merged.locations.map(\.id)) == [onlyOnA.id, onlyOnB.id])
    }

    // MARK: - Mock transport

    @Test("MockSyncTransport records sends and delivers injected payloads")
    func mockTransportRecordsAndInjects() async throws {
        let transport = MockSyncTransport()
        let outgoing = Self.makePayload(deviceID: "device-A", locations: [Self.makeRecord()])
        try await transport.send(outgoing)
        #expect(transport.sentPayloads.count == 1)
        #expect(transport.sentPayloads[0].deviceID == "device-A")

        // Injection before the stream is requested is buffered, not dropped.
        let incoming = Self.makePayload(deviceID: "device-B", locations: [])
        transport.inject(incoming)

        var iterator = transport.incomingPayloads().makeAsyncIterator()
        let received = await iterator.next()
        #expect(received?.deviceID == "device-B")
    }

    // MARK: - SyncApplier

    @MainActor
    private func makeContext() throws -> ModelContext {
        let schema = Schema([SavedLocation.self, UserPreferences.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        return ModelContext(container)
    }

    @Test("Snapshot, merge with remote, and apply round-trips through SwiftData")
    @MainActor
    func applierRoundTrip() throws {
        let context = try makeContext()
        let local = SavedLocation(id: Self.seattleID, name: "Seattle", latitude: 47.6, longitude: -122.3)
        context.insert(local)
        try context.save()

        let applier = SyncApplier(deviceID: "watch-1")
        let snapshot = try applier.snapshot(context: context, now: Self.t0)
        #expect(snapshot.locations.count == 1)
        #expect(snapshot.locations[0].name.value == "Seattle")
        #expect(snapshot.deviceID == "watch-1")

        // Remote renamed Seattle later, and added a brand-new location.
        let renamed = Self.makeRecord(name: "Home Base", nameAt: local.updatedAt.addingTimeInterval(60))
        let portlandID = UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
        let added = Self.makeRecord(id: portlandID, name: "Portland")
        let remotePrefs = Self.makePreferences(
            temperatureUnitRaw: "fahrenheit",
            temperatureAt: local.updatedAt.addingTimeInterval(60)
        )
        let remote = SyncPayload(
            deviceID: "phone-1",
            sentAt: Self.t1,
            locations: [renamed, added],
            preferences: remotePrefs
        )

        let merged = service.merge(local: snapshot, remote: remote)
        try applier.apply(merged, context: context)

        let models = try context.fetch(FetchDescriptor<SavedLocation>())
        #expect(models.count == 2)
        #expect(models.first { $0.id == Self.seattleID }?.name == "Home Base")
        #expect(models.first { $0.id == portlandID }?.name == "Portland")

        let prefs = try context.fetch(FetchDescriptor<UserPreferences>())
        #expect(prefs.first?.temperatureUnitRaw == "fahrenheit")
    }

    @Test("Applying a remote tombstone marks the local row deleted")
    @MainActor
    func applierWritesTombstone() throws {
        let context = try makeContext()
        let local = SavedLocation(id: Self.seattleID, name: "Seattle", latitude: 47.6, longitude: -122.3)
        context.insert(local)
        try context.save()

        let applier = SyncApplier(deviceID: "watch-1")
        let snapshot = try applier.snapshot(context: context, now: Self.t0)

        let tombstone = Self.makeRecord(isDeleted: true, deletedAt: local.updatedAt.addingTimeInterval(60))
        let remote = SyncPayload(
            deviceID: "phone-1",
            sentAt: Self.t1,
            locations: [tombstone],
            preferences: snapshot.preferences
        )

        let merged = service.merge(local: snapshot, remote: remote)
        let mergedRecord = merged.locations.first { $0.id == Self.seattleID }
        #expect(mergedRecord?.isDeleted == true)

        try applier.apply(merged, context: context)

        let models = try context.fetch(FetchDescriptor<SavedLocation>())
        #expect(models.count == 1)
        #expect(models[0].isTombstoned)
        #expect(models[0].deletedAt != nil)
    }
}
