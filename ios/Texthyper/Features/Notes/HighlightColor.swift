import SwiftUI

/// The highlight colours reader.css knows about. Built into the widget too.
struct HighlightColor {
    let name: String

    init(_ name: String) { self.name = name }

    static let all = ["yellow", "green", "blue", "pink", "purple"]

    /// A stronger shade, for the selection (drawn at a fraction of its tint)
    /// and its handles while a passage is being highlighted.
    var tint: Color {
        switch name {
        case "green": Color(red: 0.2, green: 0.72, blue: 0.3)
        case "blue": Color(red: 0.2, green: 0.52, blue: 1)
        case "pink": Color(red: 1, green: 0.32, blue: 0.6)
        case "purple": Color(red: 0.62, green: 0.38, blue: 1)
        default: Color(red: 1, green: 0.76, blue: 0)
        }
    }

    var swatch: Color {
        switch name {
        case "green": Color(red: 0.55, green: 0.86, blue: 0.55)
        case "blue": Color(red: 0.55, green: 0.75, blue: 1)
        case "pink": Color(red: 1, green: 0.63, blue: 0.78)
        case "purple": Color(red: 0.78, green: 0.63, blue: 1)
        default: Color(red: 1, green: 0.88, blue: 0.4)
        }
    }
}
