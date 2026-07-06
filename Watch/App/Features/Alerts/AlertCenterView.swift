import SwiftUI

/// Alert center: all active alerts, most-severe first (PRD §6.3).
struct AlertCenterView: View {
    let alerts: [WeatherAlert]

    private var sortedAlerts: [WeatherAlert] {
        AlertDeduplicator.sortedBySeverity(alerts)
    }

    var body: some View {
        Group {
            if sortedAlerts.isEmpty {
                emptyState
            } else {
                List(sortedAlerts) { alert in
                    NavigationLink {
                        AlertDetailView(alert: alert)
                    } label: {
                        row(for: alert)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(rowAccessibilityLabel(for: alert))
                    .accessibilityAddTraits(.isButton)
                }
            }
        }
        .navigationTitle("Alerts")
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("No active alerts")
                .typeScale(.body)
                .foregroundStyle(Palette.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, Spacing.pageLeading)
    }

    private func row(for alert: WeatherAlert) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            severityChip(for: alert)

            Text(alert.eventName)
                .typeScale(.body)
                .foregroundStyle(Palette.textPrimary)

            Text(alert.locationName)
                .typeScale(.caption)
                .foregroundStyle(Palette.textSecondary)

            Text("Until \(expiresLabel(for: alert))")
                .typeScale(.caption)
                .monospacedDigit()
                .foregroundStyle(Palette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Filled severity chip — matches AlertDetailView's severityChip. Using
    /// `bannerColor` as raw TEXT color directly on `Palette.background` (the
    /// prior implementation) fails WCAG 1.4.3 for cautionAmber in light theme
    /// (~2.3:1, amber-on-near-white); the filled chip pairs each severity
    /// color with its dedicated `onFillColor`, which is verified >= 4.5:1.
    private func severityChip(for alert: WeatherAlert) -> some View {
        Text(alert.severity.displayName)
            .typeScale(.micro)
            .foregroundStyle(alert.severity.onFillColor)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xxs)
            .background(alert.severity.bannerColor, in: Capsule())
    }

    private func expiresLabel(for alert: WeatherAlert) -> String {
        alert.expires.formatted(date: .omitted, time: .shortened)
    }

    private func rowAccessibilityLabel(for alert: WeatherAlert) -> String {
        String(localized: "\(alert.severity.displayName): \(alert.eventName), \(alert.locationName), until \(expiresLabel(for: alert))")
    }
}
