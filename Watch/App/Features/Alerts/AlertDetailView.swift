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

                detailRow("Effective", value: timestamp(alert.effective))
                detailRow("Expires", value: timestamp(alert.expires))
                detailRow("Location", value: alert.locationName)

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
            .accessibilityLabel("Severity: \(alert.severity.displayName)")
    }

    private var lightningLine: String? {
        guard alert.kind == .lightning,
              let distance = alert.distanceMiles,
              let direction = alert.compassDirection else { return nil }
        return "Nearest strike: \(UnitFormatter.shared.formatDistance(distance)) \(direction)"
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
        AccessibilityNotification.Announcement("Alerts cleared").post()
    }
}
