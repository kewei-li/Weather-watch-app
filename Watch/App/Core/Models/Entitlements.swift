import Foundation

enum Entitlements {
    static let maxFreeLocations = 10
    static let freeHourlyHours = 24
    static let premiumHourlyHours = 48
}

enum EntitlementFeature: String, Sendable {
    case extendedHourly
    case extraLocations
}
