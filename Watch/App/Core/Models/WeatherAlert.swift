import SwiftUI

struct WeatherAlert: Identifiable, Sendable, Equatable {
    enum Kind: Sendable, Equatable {
        case nws(event: String)
        case lightning
    }

    enum Severity: String, Sendable, Equatable, CaseIterable, Comparable {
        case extreme
        case severe
        case moderate
        case minor

        var rank: Int {
            switch self {
            case .extreme: return 3
            case .severe: return 2
            case .moderate: return 1
            case .minor: return 0
            }
        }

        static func < (lhs: Severity, rhs: Severity) -> Bool {
            lhs.rank < rhs.rank
        }

        var displayName: String {
            switch self {
            case .extreme: return String(localized: "Extreme")
            case .severe: return String(localized: "Severe")
            case .moderate: return String(localized: "Moderate")
            case .minor: return String(localized: "Minor")
            }
        }

        /// PRD §6.3: banner colored by severity. Whitelist is exactly two
        /// Palette tokens — alertRed for extreme/severe, cautionAmber below.
        var bannerColor: Color {
            switch self {
            case .extreme, .severe: return Palette.alertRed
            case .moderate, .minor: return Palette.cautionAmber
            }
        }

        /// The text color that clears WCAG 1.4.3 (4.5:1) when painted on
        /// `bannerColor`. Always use this pairing — never `textPrimary` —
        /// anywhere severity text sits on its own fill.
        var onFillColor: Color {
            switch self {
            case .extreme, .severe: return Palette.onAlertFill
            case .moderate, .minor: return Palette.onCautionFill
            }
        }
    }

    let id: UUID
    /// CAP identifier used for deduplication (PRD §6.3 frequency rules).
    let capID: String
    let kind: Kind
    let severity: Severity
    let title: String
    let summary: String
    let fullText: String
    let issuer: String
    let effective: Date
    let expires: Date
    let locationName: String
    /// Lightning only: distance to nearest strike, in miles.
    let distanceMiles: Double?
    /// Lightning only: compass direction of nearest strike, e.g. "southwest".
    let compassDirection: String?

    init(
        id: UUID = UUID(),
        capID: String,
        kind: Kind,
        severity: Severity,
        title: String,
        summary: String,
        fullText: String,
        issuer: String,
        effective: Date,
        expires: Date,
        locationName: String,
        distanceMiles: Double? = nil,
        compassDirection: String? = nil
    ) {
        self.id = id
        self.capID = capID
        self.kind = kind
        self.severity = severity
        self.title = title
        self.summary = summary
        self.fullText = fullText
        self.issuer = issuer
        self.effective = effective
        self.expires = expires
        self.locationName = locationName
        self.distanceMiles = distanceMiles
        self.compassDirection = compassDirection
    }

    /// Short event name shown in banners and list rows.
    var eventName: String {
        switch kind {
        case .nws(let event): return event
        case .lightning: return String(localized: "Lightning Nearby")
        }
    }

    /// Recommended-action text shown in the detail view.
    var recommendedAction: String {
        switch kind {
        case .lightning:
            return String(localized: "Move indoors or into a hard-topped vehicle. Wait 30 minutes after the last strike before resuming outdoor activity.")
        case .nws:
            switch severity {
            case .extreme, .severe:
                return String(localized: "Take protective action now. Move to a safe location and follow guidance from local officials.")
            case .moderate, .minor:
                return String(localized: "Stay aware of changing conditions and be prepared to act if they worsen.")
            }
        }
    }
}
