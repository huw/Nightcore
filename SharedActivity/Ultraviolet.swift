import SwiftUI

/// The approved colours. See docs/design/DESIGN.md.
enum Ultraviolet {
    /// Dark enough for white text.
    static let surface = gradient([
        p3(0.694, 0.108, 0.859), p3(0.636, 0.151, 0.927), p3(0.570, 0.194, 0.981), p3(0.488, 0.229, 0.996),
        p3(0.395, 0.225, 0.994), p3(0.297, 0.220, 0.983), p3(0.177, 0.222, 0.960),
    ])
    /// For the symbol on black or near-black.
    static let symbolColors = [
        p3(0.813, 0.282, 0.982), p3(0.703, 0.271, 0.995), p3(0.593, 0.257, 0.997), p3(0.505, 0.285, 0.997),
        p3(0.432, 0.320, 0.998), p3(0.360, 0.351, 0.998), p3(0.269, 0.372, 0.993),
    ]
    static let symbol = gradient(symbolColors)
    /// The light accent, for a filled button with white text.
    static let button = p3(0.549, 0.207, 0.989)
    static let accentOnDark = p3(0.857, 0.463, 0.995)
    static let darkActivity = Color(.sRGB, red: 0x14 / 255, green: 0x0E / 255, blue: 0x22 / 255)

    static let darkBreak = Color(.sRGB, red: 0x0C / 255, green: 0x08 / 255, blue: 0x14 / 255)
    static let darkCard = Color(.sRGB, red: 0x1A / 255, green: 0x12 / 255, blue: 0x30 / 255)
    static let buttonText = Color(.sRGB, red: 0x3B / 255, green: 0x22 / 255, blue: 0x60 / 255)

    private static func p3(_ red: Double, _ green: Double, _ blue: Double) -> Color {
        Color(.displayP3, red: red, green: green, blue: blue)
    }

    private static func gradient(_ colors: [Color]) -> LinearGradient {
        LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }
}

/// The cat-ear headphones. Takes the foreground style, fitted to its own bounds.
struct HeadphonesSymbol: View {
    var body: some View {
        Image("CatHeadphones")
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
    }
}
