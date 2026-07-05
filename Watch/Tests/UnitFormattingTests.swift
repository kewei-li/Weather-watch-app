import Foundation
import Testing
@testable import Watch

@Suite("UnitFormatter Tests")
struct UnitFormattingTests {
    let formatter = UnitFormatter.shared

    @Test("Celsius to Fahrenheit conversion")
    func celsiusToFahrenheit() {
        let result = formatter.formatTemperature(0, unit: .fahrenheit)
        #expect(result == "32°")
    }

    @Test("Celsius stays Celsius")
    func celsiusToCelsius() {
        let result = formatter.formatTemperature(20, unit: .celsius)
        #expect(result == "20°")
    }

    @Test("Fahrenheit rounding is correct")
    func fahrenheitRounding() {
        let result = formatter.formatTemperature(20, unit: .fahrenheit)
        #expect(result == "68°")
    }

    @Test("Wind speed mph conversion")
    func windSpeedMph() {
        let result = formatter.formatWindSpeed(8.94, unit: .mph)
        #expect(result == "20 mph")
    }

    @Test("Wind speed km/h conversion")
    func windSpeedKmh() {
        let result = formatter.formatWindSpeed(8.94, unit: .kmh)
        #expect(result == "32 km/h")
    }
}
