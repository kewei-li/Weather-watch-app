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
            Text(alert.severity.displayName)
                .typeScale(.micro)
                .foregroundStyle(alert.severity.bannerColor)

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

    private func expiresLabel(for alert: WeatherAlert) -> String {
        alert.expires.formatted(date: .omitted, time: .shortened)
    }

    private func rowAccessibilityLabel(for alert: WeatherAlert) -> String {
        "\(alert.severity.displayName): \(alert.eventName), \(alert.locationName), until \(expiresLabel(for: alert))"
    }
}
