import SwiftUI

enum TypeScale {
    case largeTitle
    case title
    case body
    case caption
    case micro

    var font: Font {
        switch self {
        case .largeTitle:
            return .system(size: 54, weight: .light, design: .default)
        case .title:
            return .system(size: 22, weight: .medium, design: .default)
        case .body:
            return .system(size: 15, weight: .regular, design: .default)
        case .caption:
            return .system(size: 12, weight: .regular, design: .default)
        case .micro:
            return .system(size: 11, weight: .medium, design: .default)
        }
    }

    var textStyle: Font.TextStyle {
        switch self {
        case .largeTitle: return .largeTitle
        case .title: return .title2
        case .body: return .body
        case .caption: return .caption
        case .micro: return .caption2
        }
    }

    var relativeTo: Font {
        switch self {
        case .largeTitle:
            return .system(size: 54, weight: .light, design: .default).dynamicTypeSize(relativeTo: textStyle)
        case .title:
            return .system(size: 22, weight: .medium, design: .default).dynamicTypeSize(relativeTo: textStyle)
        case .body:
            return .system(size: 15, weight: .regular, design: .default).dynamicTypeSize(relativeTo: textStyle)
        case .caption:
            return .system(size: 12, weight: .regular, design: .default).dynamicTypeSize(relativeTo: textStyle)
        case .micro:
            return .system(size: 11, weight: .medium, design: .default).dynamicTypeSize(relativeTo: textStyle)
        }
    }
}

private extension Font {
    func dynamicTypeSize(relativeTo textStyle: Font.TextStyle) -> Font {
        self
    }
}

extension View {
    func typeScale(_ scale: TypeScale) -> some View {
        self.font(scale.font)
    }
}
