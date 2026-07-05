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

    enum WeatherIconSize {
        case small
        case large

        var dimension: CGFloat {
            switch self {
            case .small: return 16
            case .large: return 24
            }
        }
    }

    var body: some View {
        Image(systemName: symbolName)
            .font(.system(size: size.dimension))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(Palette.textPrimary)
    }
}
