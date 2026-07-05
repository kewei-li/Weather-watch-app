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
