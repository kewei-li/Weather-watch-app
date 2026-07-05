import SwiftUI

enum TypeScale {
    case largeTitle
    case title
    case body
    case caption
    case micro

    var baseSize: CGFloat {
        switch self {
        case .largeTitle: return 54
        case .title: return 22
        case .body: return 15
        case .caption: return 12
        case .micro: return 11
        }
    }

    // Weight whitelist per PRD §5.3: Light (temperature display only) / Regular / Medium
    var weight: Font.Weight {
        switch self {
        case .largeTitle: return .light
        case .title: return .medium
        case .body: return .regular
        case .caption: return .regular
        case .micro: return .medium
        }
    }

    var relativeTextStyle: Font.TextStyle {
        switch self {
        case .largeTitle: return .largeTitle
        case .title: return .title2
        case .body: return .body
        case .caption: return .caption
        case .micro: return .caption2
        }
    }
}

// Relative scale: the five fixed tiers scale with Dynamic Type (incl. AX1-AX5)
// per PRD §5.3 / WCAG 1.4.4.
private struct TypeScaleModifier: ViewModifier {
    @ScaledMetric private var scaledSize: CGFloat
    private let weight: Font.Weight

    init(scale: TypeScale) {
        _scaledSize = ScaledMetric(wrappedValue: scale.baseSize, relativeTo: scale.relativeTextStyle)
        weight = scale.weight
    }

    func body(content: Content) -> some View {
        content.font(.system(size: scaledSize, weight: weight))
    }
}

extension View {
    func typeScale(_ scale: TypeScale) -> some View {
        modifier(TypeScaleModifier(scale: scale))
    }
}
