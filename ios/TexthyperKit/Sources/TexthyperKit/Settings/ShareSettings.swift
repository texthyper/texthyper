import Foundation

/// Behaviour of the share extension's Saved sheet, stored in the app group so
/// the app's Settings and the extension agree.
public enum ShareSettings {
    public static let delayKey = "shareSheetDelay"

    public enum Delay: String, CaseIterable, Identifiable, Sendable {
        case none, short, normal, long

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .none: "None"
            case .short: "Short"
            case .normal: "Normal"
            case .long: "Long"
            }
        }

        /// Seconds the sheet stays up; `nil` dismisses as soon as the save is through.
        public var seconds: Double? {
            switch self {
            case .none: nil
            case .short: 1.5
            case .normal: 4
            case .long: 8
            }
        }
    }

    public static var delay: Delay {
        get { Delay(rawValue: AppGroup.defaults.string(forKey: delayKey) ?? "") ?? .normal }
        set { AppGroup.defaults.set(newValue.rawValue, forKey: delayKey) }
    }
}
