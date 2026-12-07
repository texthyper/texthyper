import SwiftUI

/// The web app's colours (app/assets/tailwind/application.css), where the
/// system's don't match them.
extension Color {
    /// Signing up, and the same in every theme.
    static let brandYellow = Color(red: 1, green: 0.871, blue: 0.290)
    static let onYellow = Color(white: 0.067)
    static let marker = dynamic(light: 0xFAE179, dark: 0xFAE179, darkAlpha: 0.16)
    static let note = dynamic(light: 0xFFF3B0, dark: 0x4A3F12)
    static let noteInk = dynamic(light: 0x6B5300, dark: 0xF1DC8A)
    static let like = dynamic(light: 0xEF4444, dark: 0xEF4444)
    /// Behind white: switches and swipe actions. The accent itself is nearly
    /// white in dark mode.
    static let inkFill = dynamic(light: 0x111111, dark: 0x5A5A5A)

    private static func dynamic(light: UInt32, dark: UInt32, darkAlpha: CGFloat = 1) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: dark, alpha: darkAlpha) : UIColor(rgb: light) })
    }
}

extension UIColor {
    convenience init(rgb: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha
        )
    }
}

extension Font {
    /// Article titles, as on the web.
    static func literata(_ size: CGFloat, relativeTo style: TextStyle = .body) -> Font {
        .custom("Literata", size: size, relativeTo: style)
    }

    /// The homepage's and the login page's titles. It has one weight.
    static func display(_ size: CGFloat) -> Font {
        .custom("InstrumentSerif-Regular", size: size, relativeTo: .largeTitle)
    }
}

/// The word over the icon's highlighter stroke.
struct WordMark: View {
    var body: some View {
        Text("Texthyper")
            .font(.title2.weight(.semibold))
            .tracking(-0.4)
            .background {
                Image("MarkerStroke")
                    .resizable()
                    .foregroundStyle(Color.marker)
                    .padding(.horizontal, -7)
                    .padding(.vertical, 1)
            }
            .accessibilityAddTraits(.isHeader)
    }
}
