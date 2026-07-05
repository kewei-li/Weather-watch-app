import Foundation

// MARK: - Protocol

protocol AlertServiceProtocol: Sendable {
    func activeAlerts(for location: LocationDescriptor) async throws -> [WeatherAlert]
}

// MARK: - Deduplication (PRD §6.3 rule 4)

/// Pure, unit-testable implementation of the F3 frequency/dedup rules:
/// - An update to a known capID with same-or-lower severity replaces the
///   stored alert silently (no new notification).
/// - A severity upgrade for a known capID (e.g. Watch -> Warning) replaces
///   the stored alert AND should re-notify.
/// - A brand-new capID should notify.
struct AlertDeduplicator: Sendable {
    init() {}

    func evaluate(incoming: WeatherAlert, seen: [WeatherAlert]) -> (alerts: [WeatherAlert], shouldNotify: Bool) {
        var updated = seen
        if let index = updated.firstIndex(where: { $0.capID == incoming.capID }) {
            let existing = updated[index]
            updated[index] = incoming
            let isUpgrade = incoming.severity > existing.severity
            return (Self.sortedBySeverity(updated), isUpgrade)
        }
        updated.append(incoming)
        return (Self.sortedBySeverity(updated), true)
    }

    /// Most-severe first; ties broken by earlier effective time for stability.
    static func sortedBySeverity(_ alerts: [WeatherAlert]) -> [WeatherAlert] {
        alerts.sorted { lhs, rhs in
            if lhs.severity != rhs.severity {
                return lhs.severity > rhs.severity
            }
            return lhs.effective < rhs.effective
        }
    }
}

// MARK: - Mock service (no alert server exists yet)

actor MockAlertService: AlertServiceProtocol {
    func activeAlerts(for location: LocationDescriptor) async throws -> [WeatherAlert] {
        AlertDeduplicator.sortedBySeverity(Self.sampleAlerts())
    }

    /// Realistic sample alerts modeled on real NWS CAP products.
    static func sampleAlerts(now: Date = Date()) -> [WeatherAlert] {
        let thunderstorm = WeatherAlert(
            capID: "urn:oid:2.49.0.1.840.0.4d1e9c2a.SVR.KSEW.001",
            kind: .nws(event: "Severe Thunderstorm Warning"),
            severity: .severe,
            title: "Severe Thunderstorm Warning",
            summary: "60 mph wind gusts and quarter size hail near Renton, moving northeast at 25 mph.",
            fullText: """
            The National Weather Service in Seattle has issued a Severe Thunderstorm Warning for central King County in west central Washington until 4:15 PM PDT.

            At 3:22 PM PDT, a severe thunderstorm was located near Renton, moving northeast at 25 mph.

            HAZARD...60 mph wind gusts and quarter size hail.
            SOURCE...Radar indicated.
            IMPACT...Hail damage to vehicles is expected. Expect wind damage to roofs, siding, and trees.

            Locations impacted include Seattle, Bellevue, Renton, and Mercer Island.

            PRECAUTIONARY/PREPAREDNESS ACTIONS...
            For your protection, move to an interior room on the lowest floor of a building.
            """,
            issuer: "NWS Seattle",
            effective: now.addingTimeInterval(-40 * 60),
            expires: now.addingTimeInterval(80 * 60),
            locationName: "Seattle"
        )

        let lightning = WeatherAlert(
            capID: "lightning-strike-cluster-4761-12233-0847",
            kind: .lightning,
            severity: .severe,
            title: "Lightning Detected",
            summary: "Lightning detected 12 miles southwest of Seattle.",
            fullText: """
            Cloud-to-ground lightning was detected 12 miles southwest of Seattle and is within your 20-mile alert radius. Strikes in this cluster are trending closer. If you are outdoors, head to shelter now.
            """,
            issuer: "Lightning Detection Network",
            effective: now.addingTimeInterval(-5 * 60),
            expires: now.addingTimeInterval(30 * 60),
            locationName: "Seattle",
            distanceMiles: 12,
            compassDirection: "southwest"
        )

        let floodWatch = WeatherAlert(
            capID: "urn:oid:2.49.0.1.840.0.8b3f5d17.FFA.KSEW.002",
            kind: .nws(event: "Flood Watch"),
            severity: .moderate,
            title: "Flood Watch",
            summary: "Heavy rainfall of 2 to 4 inches expected. Flooding of rivers and low-lying areas is possible.",
            fullText: """
            The National Weather Service in Seattle has issued a Flood Watch for the Snoqualmie River near Carnation, in effect through Saturday evening.

            Heavy rainfall of 2 to 4 inches is expected through Saturday evening. Excessive runoff may result in flooding of rivers, creeks, streams, and other low-lying and flood-prone locations.

            PRECAUTIONARY/PREPAREDNESS ACTIONS...
            Monitor later forecasts and be alert for possible Flood Warnings. Those living in areas prone to flooding should be prepared to take action should flooding develop.
            """,
            issuer: "NWS Seattle",
            effective: now.addingTimeInterval(-3 * 60 * 60),
            expires: now.addingTimeInterval(18 * 60 * 60),
            locationName: "Seattle"
        )

        return [thunderstorm, lightning, floodWatch]
    }
}
