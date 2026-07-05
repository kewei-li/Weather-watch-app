import Foundation
import Synchronization
import WatchConnectivity

// MARK: - F1 Sync transports (PRD §6.1 / §8.1)
//
// Dual-channel design: WatchConnectivity for near-field instant sync while
// the counterpart iPhone is reachable, CloudKit private database as the
// offline / standalone-install fallback. Transports move opaque
// `SyncPayload` snapshots only — conflict resolution stays in `SyncService`.

/// Abstraction over a bidirectional payload channel.
///
/// `send` pushes the latest full-state snapshot to the counterpart;
/// `incomingPayloads` surfaces counterpart snapshots as they arrive. The
/// stream is a single-consumer stream: requesting a new stream finishes any
/// previously vended one.
protocol SyncTransport: Sendable {
    func send(_ payload: SyncPayload) async throws
    func incomingPayloads() -> AsyncStream<SyncPayload>
}

// MARK: - WatchConnectivityTransport

/// WCSession-based transport using `updateApplicationContext` for full-state
/// snapshots (PRD §6.1 rule 2): the system keeps only the latest context and
/// delivers it when the counterpart becomes reachable, which matches the
/// snapshot + LWW-merge model exactly.
///
/// Watch-only note: this app ships as a standalone watch app. When there is
/// no paired iPhone app installed — or on installs where WCSession reports
/// unsupported — this transport is deliberately INERT: `send` becomes a no-op
/// and the incoming stream simply never yields. CloudKit is the intended
/// fallback channel for that scenario (see `CloudKitTransportStub`).
///
/// - Important: `@unchecked Sendable` is the same documented exception
///   pattern as `AppLocationManager` (LocationManager.swift): WCSession is a
///   non-Sendable Objective-C delegate-based API whose callbacks arrive on a
///   background thread, so the compiler cannot verify this type. The
///   invariants that make it safe by hand: `session` is configured once in
///   `init` and never reassigned; the only mutable state (the stream
///   continuation) is guarded by a `Mutex`; encoders are created per call.
///   No other new `@unchecked Sendable` is permitted without asking first
///   (CLAUDE.md).
final class WatchConnectivityTransport: NSObject, SyncTransport, WCSessionDelegate, @unchecked Sendable {
    private static let payloadKey = "syncPayload"

    private struct State {
        var continuation: AsyncStream<SyncPayload>.Continuation?
    }

    /// `Mutex` (Synchronization framework) bridges the synchronous
    /// WCSessionDelegate callbacks into the AsyncStream without GCD —
    /// CLAUDE.md forbids DispatchQueue and semaphores.
    private let state = Mutex(State())

    /// `nil` when `WCSession.isSupported()` is false → transport is inert.
    private let session: WCSession?

    override init() {
        // Guard per task spec: on a WKWatchOnly (standalone) app there is no
        // counterpart channel, so the transport must degrade to a no-op
        // rather than crash or throw on every sync attempt.
        session = WCSession.isSupported() ? WCSession.default : nil
        super.init()
        session?.delegate = self
        session?.activate()
    }

    // MARK: SyncTransport

    func send(_ payload: SyncPayload) async throws {
        guard let session else { return } // Inert on watch-only installs.
        guard session.activationState == .activated else { return }
        let data = try JSONEncoder().encode(payload)
        try session.updateApplicationContext([Self.payloadKey: data])
    }

    func incomingPayloads() -> AsyncStream<SyncPayload> {
        AsyncStream { continuation in
            state.withLock { state in
                state.continuation?.finish()
                state.continuation = continuation
            }
        }
    }

    // MARK: WCSessionDelegate

    func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: (any Error)?
    ) {
        guard activationState == .activated else { return }
        // Surface any snapshot the counterpart pushed while we were inactive.
        deliver(applicationContext: session.receivedApplicationContext)
    }

    func session(
        _ session: WCSession,
        didReceiveApplicationContext applicationContext: [String: Any]
    ) {
        deliver(applicationContext: applicationContext)
    }

    // MARK: Private

    private func deliver(applicationContext: [String: Any]) {
        guard
            let data = applicationContext[Self.payloadKey] as? Data,
            let payload = try? JSONDecoder().decode(SyncPayload.self, from: data)
        else { return }
        _ = state.withLock { $0.continuation?.yield(payload) }
    }
}

// MARK: - CloudKitTransportStub

/// Placeholder for the CloudKit private-database channel (PRD §6.1 rule 3 —
/// standalone watch installs sync via iCloud when no iPhone is present).
///
/// Deliberately a NO-OP: a real CloudKit transport requires the iCloud /
/// CloudKit entitlements and container configuration, which are NOT
/// configured yet — entitlement changes require explicit user approval per
/// CLAUDE.md ("修改 entitlements … 必须先停下询问"). Once approved, replace
/// this stub with a CKRecord-backed implementation behind the same protocol;
/// no call sites change.
struct CloudKitTransportStub: SyncTransport {
    init() {}

    func send(_ payload: SyncPayload) async throws {
        // No-op: CloudKit channel not yet provisioned.
    }

    func incomingPayloads() -> AsyncStream<SyncPayload> {
        // Finishes immediately: nothing will ever arrive on this channel yet.
        AsyncStream { $0.finish() }
    }
}

// MARK: - MockSyncTransport

/// In-memory transport for unit tests: records every payload passed to
/// `send`, and lets tests inject counterpart payloads that are delivered
/// through `incomingPayloads()`. Injections made before a stream is requested
/// are buffered and flushed to the first stream.
///
/// Plain `Sendable` (no `@unchecked`): the only stored property is a `Mutex`
/// guarding value-type state.
final class MockSyncTransport: SyncTransport {
    private struct State {
        var sent: [SyncPayload] = []
        var buffered: [SyncPayload] = []
        var continuation: AsyncStream<SyncPayload>.Continuation?
    }

    private let state = Mutex(State())

    init() {}

    /// Every payload sent through this transport, oldest first.
    var sentPayloads: [SyncPayload] {
        state.withLock { $0.sent }
    }

    func send(_ payload: SyncPayload) async throws {
        state.withLock { $0.sent.append(payload) }
    }

    func incomingPayloads() -> AsyncStream<SyncPayload> {
        AsyncStream { continuation in
            state.withLock { state in
                state.continuation?.finish()
                state.continuation = continuation
                for payload in state.buffered {
                    continuation.yield(payload)
                }
                state.buffered.removeAll()
            }
        }
    }

    /// Simulates the counterpart device pushing `payload` to this device.
    func inject(_ payload: SyncPayload) {
        state.withLock { state in
            if let continuation = state.continuation {
                continuation.yield(payload)
            } else {
                state.buffered.append(payload)
            }
        }
    }

    /// Ends the currently vended incoming stream, if any.
    func finishIncoming() {
        state.withLock { state in
            state.continuation?.finish()
            state.continuation = nil
        }
    }
}
