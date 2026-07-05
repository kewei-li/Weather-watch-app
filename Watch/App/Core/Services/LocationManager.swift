import CoreLocation
import Foundation

protocol LocationManagerProtocol: Sendable {
    func requestAuthorization() async -> CLAuthorizationStatus
    func currentLocation() async throws -> CLLocationCoordinate2D
}

final class AppLocationManager: NSObject, LocationManagerProtocol, CLLocationManagerDelegate, @unchecked Sendable {
    // @unchecked Sendable: CLLocationManager requires main thread; delegate pattern is inherently mutable.
    // This is a known exception per CLAUDE.md — CLLocationManager cannot be made Sendable otherwise.
    private let manager = CLLocationManager()
    private var authContinuation: CheckedContinuation<CLAuthorizationStatus, Never>?
    private var locationContinuation: CheckedContinuation<CLLocationCoordinate2D, any Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestAuthorization() async -> CLAuthorizationStatus {
        let status = manager.authorizationStatus
        if status != .notDetermined {
            return status
        }

        return await withCheckedContinuation { continuation in
            self.authContinuation = continuation
            self.manager.requestWhenInUseAuthorization()
        }
    }

    func currentLocation() async throws -> CLLocationCoordinate2D {
        try await withCheckedThrowingContinuation { continuation in
            self.locationContinuation = continuation
            self.manager.requestLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        if status != .notDetermined {
            authContinuation?.resume(returning: status)
            authContinuation = nil
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let location = locations.first {
            locationContinuation?.resume(returning: location.coordinate)
            locationContinuation = nil
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        locationContinuation?.resume(throwing: error)
        locationContinuation = nil
    }
}
