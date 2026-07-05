import Foundation
import SwiftData

/// Bootstraps F1 sync into the running app.
///
/// The merge engine, applier, and transports (`SyncService`, `SyncApplier`,
/// `WatchConnectivityTransport`) were implemented and unit-tested but never
/// instantiated anywhere in app code — this type closes that gap.
///
/// Scope of this pass: consumes incoming payloads continuously (so remote
/// edits are never silently dropped) and sends the local snapshot out (a) at
/// launch, (b) periodically while foregrounded, and (c) immediately after a
/// location mutation, since PRD §6.1's acceptance criteria center on location
/// list edits. It intentionally does NOT add retry/backoff bookkeeping —
/// `SyncService`'s own doc comment already names that as future scope for the
/// actor, and `CloudKitTransportStub` is deferred pending entitlements
/// approval, so this mirrors the codebase's existing documented-deferral style
/// rather than inventing a new one.
@MainActor
@Observable
final class SyncCoordinator {
    private static let deviceIDDefaultsKey = "com.fable.weather.sync.deviceID"
    private static let outboundInterval: Duration = .seconds(30)

    private let service: SyncService
    private let transport: any SyncTransport
    private let applier: SyncApplier
    private var incomingTask: Task<Void, Never>?
    private var periodicTask: Task<Void, Never>?

    init(transport: any SyncTransport = WatchConnectivityTransport()) {
        let deviceID = Self.loadOrCreateDeviceID()
        self.service = SyncService()
        self.transport = transport
        self.applier = SyncApplier(deviceID: deviceID)
    }

    /// Starts consuming remote payloads and the periodic outbound loop. Safe
    /// to call once; a second call restarts both loops against the new
    /// context.
    func start(context: ModelContext) {
        incomingTask?.cancel()
        periodicTask?.cancel()

        incomingTask = Task { [weak self] in
            guard let self else { return }
            for await remote in self.transport.incomingPayloads() {
                await self.applyIncoming(remote, context: context)
            }
        }

        periodicTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.syncOut(context: context)
                try? await Task.sleep(for: Self.outboundInterval)
            }
        }

        Task { await syncOut(context: context) }
    }

    /// Fire-and-forget trigger for call sites right after a local mutation
    /// (e.g. adding/deleting a location) — don't block the UI action on the
    /// network round-trip.
    func notifyLocalChange(context: ModelContext) {
        Task { await syncOut(context: context) }
    }

    func syncOut(context: ModelContext) async {
        guard let local = try? applier.snapshot(context: context) else { return }
        try? await transport.send(local)
    }

    private func applyIncoming(_ remote: SyncPayload, context: ModelContext) async {
        guard let local = try? applier.snapshot(context: context) else { return }
        let merged = service.merge(local: local, remote: remote)
        let liveLocations = service.purgeTombstones(merged.locations, now: Date())
        let finalPayload = SyncPayload(
            deviceID: merged.deviceID,
            sentAt: merged.sentAt,
            locations: liveLocations,
            preferences: merged.preferences
        )
        try? applier.apply(finalPayload, context: context)
    }

    private static func loadOrCreateDeviceID() -> String {
        if let existing = UserDefaults.standard.string(forKey: deviceIDDefaultsKey) {
            return existing
        }
        let generated = UUID().uuidString
        UserDefaults.standard.set(generated, forKey: deviceIDDefaultsKey)
        return generated
    }
}
