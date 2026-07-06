import Foundation
import Testing
@testable import Watch

@Suite("SolarCalculator Tests (F7 auto theme)")
struct SolarCalculatorTests {
    /// A Gregorian calendar pinned to a fixed time zone, so hour-of-day
    /// assertions stay stable regardless of the machine running the tests.
    private static func calendar(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        return calendar
    }

    /// Noon on the given calendar day in that calendar's time zone.
    private static func date(_ year: Int, _ month: Int, _ day: Int, in calendar: Calendar) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        return calendar.date(from: components)!
    }

    @Test("San Francisco summer solstice has a morning sunrise and evening sunset")
    func sanFranciscoSummer() throws {
        let calendar = Self.calendar("America/Los_Angeles")
        let day = Self.date(2025, 6, 21, in: calendar)
        let times = try #require(
            SolarCalculator.sunTimes(
                latitude: 37.77, longitude: -122.42, date: day, calendar: calendar
            )
        )

        #expect(times.sunrise < times.sunset)

        // Compare hour-of-day in the fixed PDT calendar for timezone robustness.
        let sunriseHour = calendar.component(.hour, from: times.sunrise)
        let sunsetHour = calendar.component(.hour, from: times.sunset)

        // SF summer sunrise is ~05:48 and sunset ~20:34 PDT; assert a plausible
        // window around those (early morning / evening).
        #expect(sunriseHour >= 4 && sunriseHour <= 7)
        #expect(sunsetHour >= 19 && sunsetHour <= 22)

        // Both instants fall on the requested calendar day.
        #expect(calendar.isDate(times.sunrise, inSameDayAs: day))
        #expect(calendar.isDate(times.sunset, inSameDayAs: day))
    }

    @Test("San Francisco winter day is shorter but still sunrise-before-sunset")
    func sanFranciscoWinter() throws {
        let calendar = Self.calendar("America/Los_Angeles")
        let summer = try #require(
            SolarCalculator.sunTimes(
                latitude: 37.77, longitude: -122.42,
                date: Self.date(2025, 6, 21, in: calendar), calendar: calendar
            )
        )
        let winter = try #require(
            SolarCalculator.sunTimes(
                latitude: 37.77, longitude: -122.42,
                date: Self.date(2025, 12, 21, in: calendar), calendar: calendar
            )
        )

        #expect(winter.sunrise < winter.sunset)

        // The winter day (solstice) is shorter than the summer day.
        let summerDaylight = summer.sunset.timeIntervalSince(summer.sunrise)
        let winterDaylight = winter.sunset.timeIntervalSince(winter.sunrise)
        #expect(winterDaylight < summerDaylight)
    }

    @Test("Polar day and polar night return nil")
    func polarEdgeCases() {
        // Tromsø sits above the Arctic Circle: midnight sun in June, polar
        // night in December — the sun never crosses the horizon on either day.
        let calendar = Self.calendar("Europe/Oslo")

        let polarDay = SolarCalculator.sunTimes(
            latitude: 69.65, longitude: 18.96,
            date: Self.date(2025, 6, 21, in: calendar), calendar: calendar
        )
        #expect(polarDay == nil)

        let polarNight = SolarCalculator.sunTimes(
            latitude: 69.65, longitude: 18.96,
            date: Self.date(2025, 12, 21, in: calendar), calendar: calendar
        )
        #expect(polarNight == nil)
    }
}
