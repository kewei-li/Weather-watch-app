import SwiftUI

struct HairlineDivider: View {
    var body: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(height: 0.5)
    }
}

struct LeftAlignedText: View {
    let text: String
    let scale: TypeScale

    init(_ text: String, scale: TypeScale = .body) {
        self.text = text
        self.scale = scale
    }

    var body: some View {
        Text(text)
            .typeScale(scale)
            .foregroundStyle(Palette.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SecondaryText: View {
    let text: String
    let scale: TypeScale

    init(_ text: String, scale: TypeScale = .caption) {
        self.text = text
        self.scale = scale
    }

    var body: some View {
        Text(text)
            .typeScale(scale)
            .foregroundStyle(Palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WeatherIcon: View {
    let symbolName: String
    let size: WeatherIconSize

    // Base icon sizes (16/24 pt) scaled with Dynamic Type. @ScaledMetric grows
    // these alongside the surrounding text — including at AX sizes — relative to
    // the text style each icon sits next to: .caption for .small, .body for
    // .large. A property wrapper cannot take its base value or text style
    // dynamically, so both variants are declared and `body` selects the match.
    @ScaledMetric(relativeTo: .caption) private var smallDimension: CGFloat = 16
    @ScaledMetric(relativeTo: .body) private var largeDimension: CGFloat = 24

    enum WeatherIconSize {
        case small
        case large
    }

    private var scaledDimension: CGFloat {
        switch size {
        case .small: return smallDimension
        case .large: return largeDimension
        }
    }

    var body: some View {
        Image(systemName: symbolName)
            .font(.system(size: scaledDimension))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(Palette.textPrimary)
    }
}
