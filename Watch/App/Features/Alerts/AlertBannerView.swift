import SwiftUI

/// Compact alert banner for the overview page (PRD §6.3).
/// The filled background is the one sanctioned fill in the content layer
/// (alert state per §5.3 rule 6), colored by the highest active severity.
/// It is a plain-tap NavigationLink — it must never consume vertical drag,
/// so the vertical page container keeps its swipe/crown semantics.
struct AlertBannerView: View {
    let alerts: [WeatherAlert]

    private var sortedAlerts: [WeatherAlert] {
        AlertDeduplicator.sortedBySeverity(alerts)
    }

    var body: some View {
        if let top = sortedAlerts.first {
            NavigationLink {
                AlertCenterView(alerts: sortedAlerts)
            } label: {
                bannerContent(for: top)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText(for: top))
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(String(localized: "Opens the alert center"))
        }
    }

    private func bannerContent(for top: WeatherAlert) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(top.eventName)
                .typeScale(.body)
                .foregroundStyle(top.severity.onFillColor)
                .frame(maxWidth: .infinity, alignment: .leading)

            if sortedAlerts.count > 1 {
                Text("1 of \(sortedAlerts.count)")
                    .typeScale(.micro)
                    .monospacedDigit()
                    .foregroundStyle(top.severity.onFillColor)
            }
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
        .background(top.severity.bannerColor, in: RoundedRectangle(cornerRadius: 6))
    }

    private func accessibilityText(for top: WeatherAlert) -> String {
        if sortedAlerts.count > 1 {
            return String(localized: "\(top.severity.displayName) alert: \(top.eventName), 1 of \(sortedAlerts.count)")
        }
        return String(localized: "\(top.severity.displayName) alert: \(top.eventName)")
    }
}
