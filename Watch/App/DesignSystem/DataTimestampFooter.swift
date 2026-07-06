import SwiftUI

/// Shared data-freshness footer: a single leading-aligned line reading
/// "Data as of HH:mm", styled as a tertiary caption with monospaced digits.
///
/// This reuses the existing localized catalog key `"Data as of %@"` (already
/// translated to `"数据截至 %@"`) — the same key rendered by the map's data
/// caption — so no new localizable strings are introduced.
///
/// The clock string is produced by `DateFormatting.clock(_:)`, which is
/// `@MainActor`-isolated; that is free here because SwiftUI view bodies already
/// run on the main actor.
struct DataTimestampFooter: View {
    private let date: Date

    init(_ date: Date) {
        self.date = date
    }

    var body: some View {
        // Formatted once on the main actor; the same string backs both the
        // visible label and the VoiceOver label so the "%@" catalog key is reused.
        let time = DateFormatting.clock(date)
        Text("Data as of \(time)")
            .typeScale(.caption)
            .monospacedDigit()
            .foregroundStyle(Palette.textTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Monospaced digits are a rendering detail; an explicit label keeps
            // VoiceOver reading the timestamp as a natural sentence.
            .accessibilityLabel(Text("Data as of \(time)"))
    }
}
