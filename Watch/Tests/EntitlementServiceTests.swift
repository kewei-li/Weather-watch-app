import Foundation
import Testing
@testable import Watch

@Suite("EntitlementService Tests")
struct EntitlementServiceTests {
    @Test("Free tier denies all premium features")
    func freeTierDeniesAll() {
        let service = EntitlementService()
        #expect(!service.isEntitled(.extendedHourly))
        #expect(!service.isEntitled(.extraLocations))
    }

    @Test("Mock service can enable features")
    func mockCanEnable() {
        let service = MockEntitlementService(enabledFeatures: [.extendedHourly])
        #expect(service.isEntitled(.extendedHourly))
        #expect(!service.isEntitled(.extraLocations))
    }

    @Test("Free hourly limit is 24")
    func freeHourlyLimit() {
        #expect(Entitlements.freeHourlyHours == 24)
    }

    @Test("Free location limit is 10")
    func freeLocationLimit() {
        #expect(Entitlements.maxFreeLocations == 10)
    }
}
