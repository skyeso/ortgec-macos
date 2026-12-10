import CoreGraphics
import Foundation

enum CornerSize: Int, CaseIterable {
    case small = 12
    case medium = 16
    case large = 20

    var radius: CGFloat {
        CGFloat(rawValue)
    }

    var title: String {
        switch self {
        case .small:
            return "Küçük (12pt)"
        case .medium:
            return "Orta (16pt)"
        case .large:
            return "Büyük (20pt)"
        }
    }
}

enum Preferences {
    private static let isEnabledKey = "isEnabled"
    private static let roundedCornersKey = "roundedCornersEnabled"
    private static let cornerRadiusKey = "cornerRadius"
    private static let hideMenuBarIconKey = "hideMenuBarIcon"
    private static let hasShownHideIconAlertKey = "hasShownHideIconAlert"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            isEnabledKey: true,
            roundedCornersKey: true,
            cornerRadiusKey: CornerSize.medium.rawValue,
            hideMenuBarIconKey: false,
            hasShownHideIconAlertKey: false
        ])
    }

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: isEnabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: isEnabledKey) }
    }

    static var roundedCornersEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: roundedCornersKey) }
        set { UserDefaults.standard.set(newValue, forKey: roundedCornersKey) }
    }

    static var cornerSize: CornerSize {
        get {
            let raw = UserDefaults.standard.integer(forKey: cornerRadiusKey)
            return CornerSize(rawValue: raw) ?? .medium
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: cornerRadiusKey)
        }
    }

    static var hideMenuBarIcon: Bool {
        get { UserDefaults.standard.bool(forKey: hideMenuBarIconKey) }
        set { UserDefaults.standard.set(newValue, forKey: hideMenuBarIconKey) }
    }

    static var hasShownHideIconAlert: Bool {
        get { UserDefaults.standard.bool(forKey: hasShownHideIconAlertKey) }
        set { UserDefaults.standard.set(newValue, forKey: hasShownHideIconAlertKey) }
    }
}
