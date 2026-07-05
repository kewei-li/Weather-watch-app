import Foundation

protocol EntitlementServiceProtocol: Sendable {
    func isEntitled(_ feature: EntitlementFeature) -> Bool
}

struct EntitlementService: EntitlementServiceProtocol {
    func isEntitled(_ feature: EntitlementFeature) -> Bool {
        // Free tier — no premium features enabled yet
        // When StoreKit is integrated, this will check purchase status
        false
    }
}

struct MockEntitlementService: EntitlementServiceProtocol {
    var enabledFeatures: Set<EntitlementFeature> = []

    func isEntitled(_ feature: EntitlementFeature) -> Bool {
        enabledFeatures.contains(feature)
    }
}
