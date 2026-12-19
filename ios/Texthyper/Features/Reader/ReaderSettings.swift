import Foundation
import Observation
import SwiftUI

/// Typography and theme for the reader, persisted in UserDefaults.
@MainActor
@Observable
final class ReaderSettings {
    enum Theme: String, CaseIterable, Identifiable {
        case system, light, sepia, dark, black
        var id: String { rawValue }
        var title: String {
            switch self {
            case .system: "Auto"
            case .light: "Light"
            case .sepia: "Sepia"
            case .dark: "Dark"
            case .black: "Black"
            }
        }
    }

    struct Font: Identifiable, Hashable {
        let id: String
        let title: String
        /// The CSS stack. `ui-serif` is New York and `ui-sans-serif` San Francisco on Apple platforms.
        let css: String
        let serif: Bool

        static let all: [Font] = [
            Font(id: "literata", title: "Literata", css: "Literata, Georgia, serif", serif: true),
            Font(id: "new-york", title: "New York", css: "ui-serif, 'New York', Georgia, serif", serif: true),
            Font(id: "charter", title: "Charter", css: "Charter, 'Iowan Old Style', Georgia, serif", serif: true),
            Font(id: "georgia", title: "Georgia", css: "Georgia, serif", serif: true),
            Font(id: "palatino", title: "Palatino", css: "Palatino, 'Palatino Linotype', 'Book Antiqua', serif", serif: true),
            Font(id: "iowan", title: "Iowan Old Style", css: "'Iowan Old Style', Georgia, serif", serif: true),
            Font(id: "san-francisco", title: "San Francisco", css: "ui-sans-serif, -apple-system, system-ui, sans-serif", serif: false),
            Font(id: "avenir", title: "Avenir Next", css: "'Avenir Next', Avenir, sans-serif", serif: false),
            Font(id: "helvetica", title: "Helvetica Neue", css: "'Helvetica Neue', Helvetica, Arial, sans-serif", serif: false),
            Font(id: "ui-rounded", title: "SF Rounded", css: "ui-rounded, ui-sans-serif, sans-serif", serif: false),
        ]

        static func named(_ id: String) -> Font {
            all.first { $0.id == id } ?? all[0]
        }
    }

    enum Width: Int, CaseIterable, Identifiable {
        case narrow = 0, normal, wide, full
        var id: Int { rawValue }
        var maxWidthEm: Double? {
            switch self {
            case .narrow: 30
            case .normal: 36
            case .wide: 44
            case .full: nil
            }
        }
    }

    static let fontSizeRange = 0 ... 12
    static let lineHeightRange = 0 ... 4
    /// Key points at the top of articles, where Apple Intelligence is on.
    static let keyPointsKey = "reader.keyPoints"
    /// A selection becomes a highlight when the finger lifts, with no menu:
    /// how the app worked until December 2026. Off: the selection keeps the
    /// system menu, with Highlight and Note first.
    static let highlightOnLiftKey = "reader.highlightOnLift"
    /// The sheet that told someone used to highlighting on lift about the change has shown.
    static let selectionIntroSeenKey = "reader.selectionIntroSeen"

    var theme: Theme { didSet { save() } }
    var fontID: String { didSet { save() } }
    var fontSize: Int { didSet { save() } }
    var lineHeight: Int { didSet { save() } }
    var width: Width { didSet { save() } }
    var justify: Bool { didSet { save() } }
    /// Two pages side by side where the reader is wide enough (`fitsTwoPages`).
    var twoPages: Bool { didSet { save() } }
    /// Whether a page of the two turns over like paper, or the next pair just slides in.
    var pageTurns: Bool { didSet { save() } }
    /// Whether the window has room for two pages, so Text Settings offers them. Not stored.
    var twoPagesAvailable = false

    /// Room for two columns of text that are wider than they'd be on a phone:
    /// the iPhone Duo open (951 by 669 points), an iPad in landscape. Not an
    /// ordinary iPhone on its side, which is wide enough but far too short.
    static func fitsTwoPages(_ size: CGSize) -> Bool {
        size.width >= 700 && size.width > size.height && size.height >= 500
    }

    /// A view's size with what the bars take of it, which is the same
    /// whether they show or not.
    nonisolated static func fullSize(_ geometry: GeometryProxy) -> CGSize {
        let insets = geometry.safeAreaInsets
        return CGSize(width: geometry.size.width + insets.leading + insets.trailing, height: geometry.size.height + insets.top + insets.bottom)
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        theme = Theme(rawValue: defaults.string(forKey: "reader.theme") ?? "") ?? .system
        fontID = defaults.string(forKey: "reader.font") ?? Font.all[0].id
        fontSize = defaults.object(forKey: "reader.fontSize") as? Int ?? 5
        lineHeight = defaults.object(forKey: "reader.lineHeight") as? Int ?? 2
        width = Width(rawValue: defaults.integer(forKey: "reader.width")) ?? .normal
        justify = defaults.bool(forKey: "reader.justify")
        // On unless turned off on the iPhone Duo, the phone that opens like
        // a book; an iPad keeps its one column until asked.
        twoPages = defaults.object(forKey: "reader.twoPages") == nil ? UIDevice.current.userInterfaceIdiom == .phone : defaults.bool(forKey: "reader.twoPages")
        pageTurns = defaults.object(forKey: "reader.pageTurns") == nil || defaults.bool(forKey: "reader.pageTurns")
    }

    var font: Font { Font.named(fontID) }

    /// Body text size in CSS pixels for the current step.
    var fontSizePixels: Double {
        [14, 15, 16, 17, 18, 19, 20, 22, 24, 26, 28, 32, 36][max(0, min(fontSize, 12))]
    }

    var lineHeightValue: Double {
        [1.35, 1.45, 1.55, 1.7, 1.9][max(0, min(lineHeight, 4))]
    }

    /// The theme to render for the current system appearance.
    func resolvedTheme(colorScheme: ColorScheme) -> Theme {
        theme == .system ? (colorScheme == .dark ? .dark : .light) : theme
    }

    /// Light or dark for the app, or nil to follow the system.
    var preferredColorScheme: ColorScheme? {
        theme == .system ? nil : (theme.isDark ? .dark : .light)
    }

    /// What `texthyper.applySettings` in the page expects.
    func pageSettings(colorScheme: ColorScheme) -> [String: Any] {
        [
            "theme": resolvedTheme(colorScheme: colorScheme).rawValue,
            "fontFamily": font.css,
            "fontSize": fontSizePixels,
            "lineHeight": lineHeightValue,
            "maxWidth": width.maxWidthEm.map { "\($0)em" } ?? "none",
            "justify": justify,
        ]
    }

    private func save() {
        defaults.set(theme.rawValue, forKey: "reader.theme")
        defaults.set(fontID, forKey: "reader.font")
        defaults.set(fontSize, forKey: "reader.fontSize")
        defaults.set(lineHeight, forKey: "reader.lineHeight")
        defaults.set(width.rawValue, forKey: "reader.width")
        defaults.set(justify, forKey: "reader.justify")
        defaults.set(twoPages, forKey: "reader.twoPages")
        defaults.set(pageTurns, forKey: "reader.pageTurns")
    }
}

extension ReaderSettings.Theme {
    var background: Color {
        switch self {
        case .system, .light: Color(red: 1, green: 1, blue: 1)
        case .sepia: Color(UIColor(rgb: 0xF8F1E3))
        case .dark: Color(UIColor(rgb: 0x161616))
        case .black: .black
        }
    }

    var foreground: Color {
        switch self {
        case .system, .light: Color(UIColor(rgb: 0x111111))
        case .sepia: Color(UIColor(rgb: 0x3B3026))
        case .dark: Color(UIColor(rgb: 0xF0F0F0))
        case .black: Color(UIColor(rgb: 0xE6E6E6))
        }
    }

    var isDark: Bool { self == .dark || self == .black }
}
