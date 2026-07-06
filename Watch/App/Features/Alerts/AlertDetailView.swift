import SwiftUI

/// Full alert detail (PRD §6.3): event, severity, timing, issuer, CAP full
/// text, lightning distance/direction when present, and recommended action.
/// All content is plain text in a leading-aligned VStack so VoiceOver reads
/// it in visual top-to-bottom order.
struct AlertDetailView: View {
    let alert: WeatherAlert

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text(alert.eventName)
                    .typeScale(.title)
                    .foregroundStyle(Palette.textPrimary)

                severityChip

                detailRow(String(localized: "Effective"), value: timestamp(alert.effective))
                detailRow(String(localized: "Expires"), value: timestamp(alert.expires))
                detailRow(String(localized: "Location"), value: alert.locationName)

                Text("Issued by \(alert.issuer)")
                    .typeScale(.caption)
                    .foregroundStyle(Palette.textSecondary)

                HairlineDivider()

                if let lightningLine {
                    Text(lightningLine)
                        .typeScale(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Palette.textPrimary)
                }

                Text(alert.fullText)
                    .typeScale(.caption)
                    .foregroundStyle(Palette.textPrimary)

                HairlineDivider()

                Text("Recommended action")
                    .typeScale(.caption)
                    .foregroundStyle(Palette.textTertiary)

                Text(alert.recommendedAction)
                    .typeScale(.caption)
                    .foregroundStyle(Palette.textPrimary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, Spacing.pageLeading)
            .padding(.trailing, Spacing.sm)
        }
        .navigationTitle(alert.eventName)
    }

    /// Filled severity chip — sanctioned alert-state fill per PRD §5.3 rule 6.
    private var severityChip: some View {
        Text(alert.severity.displayName)
            .typeScale(.micro)
            .foregroundStyle(alert.severity.onFillColor)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xxs)
            .background(alert.severity.bannerColor, in: Capsule())
            .accessibilityLabel(String(localized: "Severity: \(alert.severity.displayName)"))
    }

    private var lightningLine: String? {
        guard alert.kind == .lightning,
              let distance = alert.distanceMiles,
              let direction = alert.compassDirection else { return nil }
        return String(localized: "Nearest strike: \(UnitFormatter.shared.formatDistance(distance)) \(Self.localizedCompass(direction))")
    }

    /// Localizes a hardcoded English compass word (e.g. `"southwest"`) so the
    /// lightning-distance line reads in the user's language. Unknown values are
    /// passed through unchanged.
    private static func localizedCompass(_ direction: String) -> String {
        switch direction.lowercased() {
        case "north": return String(localized: "north")
        case "south": return String(localized: "south")
        case "east": return String(localized: "east")
        case "west": return String(localized: "west")
        case "northeast": return String(localized: "northeast")
        case "northwest": return String(localized: "northwest")
        case "southeast": return String(localized: "southeast")
        case "southwest": return String(localized: "southwest")
        default: return direction
        }
    }

    private func detailRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .typeScale(.caption)
                .foregroundStyle(Palette.textSecondary)
            Spacer()
            Text(value)
                .typeScale(.caption)
                .monospacedDigit()
                .foregroundStyle(Palette.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }

    private func timestamp(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}

/// Accessibility helper for alert state changes (WCAG 4.1.3, PRD §7.4):
/// when the active-alert list transitions to empty, the caller announces
/// "Alerts cleared" via an AX announcement — spoken without moving focus.
enum AlertAccessibility {
    @MainActor
    static func announceCleared() {
        AccessibilityNotification.Announcement(String(localized: "Alerts cleared")).post()
    }
}
