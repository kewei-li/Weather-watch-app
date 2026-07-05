import Foundation
import SwiftUI
import Testing
@testable import Watch

@Suite("AlertService Tests")
struct AlertServiceTests {
    private let deduplicator = AlertDeduplicator()
    private let referenceDate = Date(timeIntervalSince1970: 1_750_000_000)

    private func makeAlert(
        capID: String = "urn:test:cap:001",
        kind: WeatherAlert.Kind = .nws(event: "Flood Watch"),
        severity: WeatherAlert.Severity = .moderate,
        title: String = "Flood Watch",
        effectiveOffset: TimeInterval = -3600
    ) -> WeatherAlert {
        WeatherAlert(
            capID: capID,
            kind: kind,
            severity: severity,
            title: title,
            summary: "Summary",
            fullText: "Full CAP text",
            issuer: "NWS Seattle",
            effective: referenceDate.addingTimeInterval(effectiveOffset),
            expires: referenceDate.addingTimeInterval(7200),
            locationName: "Seattle"
        )
    }

    // MARK: - Deduplicator (PRD §6.3 frequency rules)

    @Test("Update with same severity replaces silently")
    func sameSeverityUpdateDoesNotNotify() {
        let original = makeAlert(severity: .moderate, title: "Flood Watch")
        let update = makeAlert(severity: .moderate, title: "Flood Watch (updated)")

        let result = deduplicator.evaluate(incoming: update, seen: [original])

        #expect(result.shouldNotify == false)
        #expect(result.alerts.count == 1)
        #expect(result.alerts.first?.title == "Flood Watch (updated)")
    }

    @Test("Update with lower severity replaces silently")
    func downgradeDoesNotNotify() {
        let original = makeAlert(severity: .severe)
        let downgrade = makeAlert(severity: .moderate, title: "Downgraded")

        let result = deduplicator.evaluate(incoming: downgrade, seen: [original])

        #expect(result.shouldNotify == false)
        #expect(result.alerts.count == 1)
        #expect(result.alerts.first?.severity == .moderate)
    }

    @Test("Severity upgrade replaces and notifies")
    func upgradeNotifies() {
        let watch = makeAlert(
            kind: .nws(event: "Tornado Watch"),
            severity: .moderate,
            title: "Tornado Watch"
        )
        let warning = makeAlert(
            kind: .nws(event: "Tornado Warning"),
            severity: .severe,
            title: "Tornado Warning"
        )

        let result = deduplicator.evaluate(incoming: warning, seen: [watch])

        #expect(result.shouldNotify == true)
        #expect(result.alerts.count == 1)
        #expect(result.alerts.first?.severity == .severe)
        #expect(result.alerts.first?.title == "Tornado Warning")
    }

    @Test("Brand-new capID notifies")
    func newCapIDNotifies() {
        let existing = makeAlert(capID: "urn:test:cap:001")
        let brandNew = makeAlert(capID: "urn:test:cap:002", severity: .minor, title: "Wind Advisory")

        let result = deduplicator.evaluate(incoming: brandNew, seen: [existing])

        #expect(result.shouldNotify == true)
        #expect(result.alerts.count == 2)
        #expect(result.alerts.contains { $0.capID == "urn:test:cap:002" })
    }

    @Test("Deduplicator output is sorted most-severe first")
    func deduplicatorSortsBySeverity() {
        let minor = makeAlert(capID: "cap-minor", severity: .minor)
        let extreme = makeAlert(capID: "cap-extreme", severity: .extreme)
        let moderate = makeAlert(capID: "cap-moderate", severity: .moderate)

        var alerts: [WeatherAlert] = []
        for incoming in [minor, extreme, moderate] {
            alerts = deduplicator.evaluate(incoming: incoming, seen: alerts).alerts
        }

        #expect(alerts.map(\.severity) == [.extreme, .moderate, .minor])
    }

    // MARK: - Severity ordering

    @Test("Severity ranks order extreme highest")
    func severityOrdering() {
        #expect(WeatherAlert.Severity.extreme > .severe)
        #expect(WeatherAlert.Severity.severe > .moderate)
        #expect(WeatherAlert.Severity.moderate > .minor)
    }

    @Test("Mock service returns alerts sorted most-severe first")
    func mockServiceSorted() async throws {
        let service = MockAlertService()
        let location = LocationDescriptor(id: UUID(), latitude: 47.6, longitude: -122.3)

        let alerts = try await service.activeAlerts(for: location)

        #expect((2...3).contains(alerts.count))
        let ranks = alerts.map(\.severity.rank)
        #expect(ranks == ranks.sorted(by: >))
        #expect(Set(alerts.map(\.capID)).count == alerts.count)

        let lightning = alerts.first { $0.kind == .lightning }
        #expect(lightning?.distanceMiles == 12)
        #expect(lightning?.compassDirection == "southwest")
    }

    // MARK: - Color mapping (two-token whitelist)

    @Test("Severity color mapping stays within the two-token whitelist")
    func severityColorWhitelist() {
        #expect(WeatherAlert.Severity.extreme.bannerColor == Palette.alertRed)
        #expect(WeatherAlert.Severity.severe.bannerColor == Palette.alertRed)
        #expect(WeatherAlert.Severity.moderate.bannerColor == Palette.cautionAmber)
        #expect(WeatherAlert.Severity.minor.bannerColor == Palette.cautionAmber)

        let whitelist: Set<Color> = [Palette.alertRed, Palette.cautionAmber]
        for severity in WeatherAlert.Severity.allCases {
            #expect(whitelist.contains(severity.bannerColor))
        }
    }

    @Test("Each severity's onFillColor is the dedicated contrast-safe pairing for its bannerColor")
    func severityOnFillColorPairing() {
        // Regression test for a WCAG 1.4.3 failure: textPrimary-on-bannerColor
        // measured as low as 1.51:1 (white on cautionAmber, dark theme).
        // onFillColor must never equal textPrimary/textSecondary/textTertiary —
        // it has to be the severity-specific token, not the page-text token.
        let pageTextTokens: Set<Color> = [Palette.textPrimary, Palette.textSecondary, Palette.textTertiary]

        #expect(WeatherAlert.Severity.extreme.onFillColor == Palette.onAlertFill)
        #expect(WeatherAlert.Severity.severe.onFillColor == Palette.onAlertFill)
        #expect(WeatherAlert.Severity.moderate.onFillColor == Palette.onCautionFill)
        #expect(WeatherAlert.Severity.minor.onFillColor == Palette.onCautionFill)

        for severity in WeatherAlert.Severity.allCases {
            #expect(!pageTextTokens.contains(severity.onFillColor))
        }
    }
}
