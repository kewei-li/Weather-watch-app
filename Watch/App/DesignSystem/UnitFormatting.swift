import Foundation

enum TemperatureUnit: String, Codable, Sendable, CaseIterable {
    case fahrenheit
    case celsius
    case system

    var unitTemperature: UnitTemperature {
        switch self {
        case .fahrenheit: return .fahrenheit
        case .celsius: return .celsius
        case .system:
            return Locale.current.measurementSystem == .metric ? .celsius : .fahrenheit
        }
    }
}

enum WindSpeedUnit: String, Codable, Sendable, CaseIterable {
    case mph
    case kmh
    case system

    var unitSpeed: UnitSpeed {
        switch self {
        case .mph: return .milesPerHour
        case .kmh: return .kilometersPerHour
        case .system:
            return Locale.current.measurementSystem == .metric ? .kilometersPerHour : .milesPerHour
        }
    }
}

enum AppTheme: String, Codable, Sendable, CaseIterable {
    case dark
    case light
    case auto
}

struct UnitFormatter: Sendable {
    static let shared = UnitFormatter()

    func formatTemperature(_ celsius: Double, unit: TemperatureUnit) -> String {
        let measurement = Measurement(value: celsius, unit: UnitTemperature.celsius)
        let converted = measurement.converted(to: unit.unitTemperature)
        return "\(Int(converted.value.rounded()))°"
    }

    func formatWindSpeed(_ metersPerSecond: Double, unit: WindSpeedUnit) -> String {
        let measurement = Measurement(value: metersPerSecond, unit: UnitSpeed.metersPerSecond)
        let converted = measurement.converted(to: unit.unitSpeed)
        return "\(Int(converted.value.rounded())) \(unit.abbreviation)"
    }

    func formatDistance(_ miles: Double) -> String {
        let measurement = Measurement(value: miles, unit: UnitLength.miles)
        return "\(Int(measurement.value.rounded())) mi"
    }
}

private extension WindSpeedUnit {
    var abbreviation: String {
        switch self {
        case .mph: return "mph"
        case .kmh: return "km/h"
        case .system:
            return Locale.current.measurementSystem == .metric ? "km/h" : "mph"
        }
    }
}
