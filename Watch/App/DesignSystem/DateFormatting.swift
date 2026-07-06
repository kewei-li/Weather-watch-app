import Foundation

/// Centralized, cached date formatting for the design system.
///
/// `DateFormatter` allocation and configuration is expensive, and these helpers
/// are invoked once per table row (e.g. every hourly/daily forecast cell), so
/// creating a fresh formatter per call showed up as a measurable per-scroll cost.
/// To fix that, each distinct format is backed by a single, lazily-created
/// `DateFormatter` instance that is configured once and reused for every call.
///
/// `DateFormatter` is a reference type and is not `Sendable`, so the entire enum
/// — including its static formatter cache — is confined to the main actor. Every
/// caller is a `@MainActor` SwiftUI view, so this is free at the call site and
/// guarantees the shared, mutable formatter instances are only ever touched from
/// the main actor.
@MainActor
enum DateFormatting {
    /// 12-hour hour, lowercased. Reproduces the old `dateFormat = "ha"` output
    /// passed through `.lowercased()`, e.g. `"9pm"`.
    static func hour(_ date: Date) -> String {
        hourFormatter.string(from: date).lowercased()
    }

    /// Short weekday, e.g. `"Wed"`. Replaces `dateFormat = "EEE"`.
    static func weekday(_ date: Date) -> String {
        weekdayFormatter.string(from: date)
    }

    /// 24-hour clock time, e.g. `"14:30"`. Replaces `dateFormat = "HH:mm"`.
    static func clock(_ date: Date) -> String {
        clockFormatter.string(from: date)
    }

    /// Long weekday with abbreviated month and day, e.g. `"Wednesday, Jul 5"`.
    /// Replaces `dateFormat = "EEEE, MMM d"`.
    static func longDay(_ date: Date) -> String {
        longDayFormatter.string(from: date)
    }

    // MARK: - Cached formatters

    private static let hourFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "ha"
        return formatter
    }()

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return formatter
    }()

    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private static let longDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter
    }()
}
