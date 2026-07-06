import Foundation

/// Computes local sunrise and sunset instants for a coordinate using the NOAA
/// sunrise-equation algorithm — solar mean anomaly, equation of the center,
/// ecliptic longitude, equation of time (baked into the solar transit term),
/// solar declination, and the sunrise hour angle. Foundation math only, no
/// third-party dependencies.
///
/// The returned values are absolute `Date` instants (not wall-clock strings),
/// so callers may compare them directly against `Date()`.
///
/// Fixes L2: the watch "auto" theme follows the current location's real
/// sunrise/sunset (PRD F7) instead of a fixed hour heuristic.
///
/// A caseless enum: a pure namespace with no stored state, trivially `Sendable`
/// and callable from any isolation context.
enum SolarCalculator {
    /// Altitude of the solar disc's center at the official sunrise/sunset,
    /// including standard atmospheric refraction (−0.833°), per NOAA.
    private static let sunHorizonAngle = -0.833

    /// Earth's axial tilt (obliquity of the ecliptic), in degrees.
    private static let earthTilt = 23.44

    /// Sunrise and sunset for the calendar day containing `date` at the given
    /// coordinate.
    ///
    /// Returns `nil` for the polar day / polar night edge cases, where the sun
    /// never crosses the horizon and no rise or set exists (e.g. above the
    /// Arctic Circle around the solstices).
    ///
    /// - Parameters:
    ///   - latitude: Degrees north, in −90…90.
    ///   - longitude: Degrees east, in −180…180.
    ///   - date: Any instant on the target day.
    ///   - calendar: Resolves which calendar day `date` falls on; the
    ///     computation is anchored to that day's start. Defaults to `.current`.
    /// - Returns: A `(sunrise, sunset)` pair of absolute instants, or `nil` for
    ///   polar day/night.
    static func sunTimes(
        latitude: Double,
        longitude: Double,
        date: Date,
        calendar: Calendar = .current
    ) -> (sunrise: Date, sunset: Date)? {
        // Anchor to the start of the target day so the result depends only on
        // the calendar date, not the time-of-day of the instant passed in.
        let dayStart = calendar.startOfDay(for: date)

        // Julian date of that instant (JD epoch is noon UTC, 4713 BC).
        let julianDate = dayStart.timeIntervalSince1970 / 86_400.0 + 2_440_587.5

        // Whole days since the J2000.0 epoch (2000-01-01 12:00 TT). The 0.0008
        // term is a leap-second / terrestrial-time correction; rounding up
        // lands the mean solar time on the target day's noon cycle.
        let daysSinceEpoch = (julianDate - 2_451_545.0 + 0.0008).rounded(.up)

        // Mean solar time at this longitude (west-longitude convention).
        let meanSolarTime = daysSinceEpoch - longitude / 360.0

        // Solar mean anomaly, degrees.
        let meanAnomaly = (357.5291 + 0.985_600_28 * meanSolarTime)
            .truncatingRemainder(dividingBy: 360.0)
        let meanAnomalyRadians = meanAnomaly * .pi / 180.0

        // Equation of the center, degrees.
        let center = 1.9148 * sin(meanAnomalyRadians)
            + 0.0200 * sin(2 * meanAnomalyRadians)
            + 0.0003 * sin(3 * meanAnomalyRadians)

        // Ecliptic longitude of the sun, degrees (perihelion offset 102.9372°).
        let eclipticLongitude = (meanAnomaly + center + 180.0 + 102.9372)
            .truncatingRemainder(dividingBy: 360.0)
        let eclipticLongitudeRadians = eclipticLongitude * .pi / 180.0

        // Julian date of solar transit (local solar noon). The final two terms
        // are the equation of time.
        let solarTransit = 2_451_545.0 + meanSolarTime
            + 0.0053 * sin(meanAnomalyRadians)
            - 0.0069 * sin(2 * eclipticLongitudeRadians)

        // Solar declination.
        let declinationSin = sin(eclipticLongitudeRadians) * sin(earthTilt * .pi / 180.0)
        let declination = asin(declinationSin)

        let latitudeRadians = latitude * .pi / 180.0

        // Hour angle at sunrise/sunset.
        let numerator = sin(sunHorizonAngle * .pi / 180.0)
            - sin(latitudeRadians) * declinationSin
        let denominator = cos(latitudeRadians) * cos(declination)

        // Guard against division blow-up at the geographic poles.
        guard denominator != 0 else { return nil }

        let cosHourAngle = numerator / denominator

        // |cos| > 1 means the sun never reaches the horizon: polar day/night.
        guard cosHourAngle >= -1.0, cosHourAngle <= 1.0 else { return nil }

        let hourAngle = acos(cosHourAngle) * 180.0 / .pi // degrees

        let julianSunrise = solarTransit - hourAngle / 360.0
        let julianSunset = solarTransit + hourAngle / 360.0

        return (
            sunrise: dateFromJulian(julianSunrise),
            sunset: dateFromJulian(julianSunset)
        )
    }

    /// Converts a Julian date back into an absolute `Date`.
    private static func dateFromJulian(_ julian: Double) -> Date {
        Date(timeIntervalSince1970: (julian - 2_440_587.5) * 86_400.0)
    }
}
