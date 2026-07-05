import SwiftUI

enum Palette {
    // MARK: - Text

    static var textPrimary: Color { Color("TextPrimary") }
    static var textSecondary: Color { Color("TextSecondary") }
    static var textTertiary: Color { Color("TextTertiary") }

    // MARK: - Background

    static var background: Color { Color("Background") }

    // MARK: - Functional Colors (whitelist per PRD §5.3)

    static var precipBlue: Color { Color("PrecipBlue") }
    static var alertRed: Color { Color("AlertRed") }
    static var cautionAmber: Color { Color("CautionAmber") }

    /// Text color for content painted on the `alertRed` fill (WeatherAlert
    /// banners/chips). Verified against the actual asset RGB values to clear
    /// WCAG 1.4.3's 4.5:1 minimum: near-black on `alertRed`'s dark-theme value
    /// (6.17:1) and white on its light-theme value (4.99:1) — the reverse of
    /// `textPrimary`'s usual white-dark/near-black-light pairing, because
    /// `alertRed`'s own luminance runs the opposite way across themes. Do not
    /// substitute `textPrimary` here — it fails as low as 3.41:1.
    static var onAlertFill: Color { Color("OnAlertFill") }

    /// Text color for content painted on the `cautionAmber` fill. Unlike
    /// `alertRed`, both theme variants of `cautionAmber` are bright enough
    /// that near-black text clears 4.5:1 in both (13.9:1 dark, 8.5:1 light),
    /// so this token is intentionally NOT theme-adaptive.
    static var onCautionFill: Color { Color("OnCautionFill") }
    static var chartWarm: Color { Color("ChartWarm") }
    static var chartCool: Color { Color("ChartCool") }

    // MARK: - Divider

    static var hairline: Color { Color("Hairline") }

    // MARK: - Particle tokens

    static var particleSunWarm: Color { Color("ParticleSunWarm") }
    static var particleCloudGray: Color { Color("ParticleCloudGray") }
    static var particleRainBlue: Color { Color("ParticleRainBlue") }
    static var particleSnow: Color { Color("ParticleSnow") }
    static var particleFlash: Color { Color("ParticleFlash") }
}
