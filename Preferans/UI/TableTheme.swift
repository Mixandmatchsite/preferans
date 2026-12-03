import SwiftUI
import CardGameUI
import PreferansEngine

/// The shared portfolio theme. Preferans keeps its historical name so the
/// rest of the app reads `TableTheme` and `\.tableTheme` unchanged.
public typealias TableTheme = FeltTheme

/// A theme is presentation state. It never changes a match, a seat, or a rule.
/// Raw values are persisted under `SettingsKeys.appTheme`; never rename them.
public enum AppTheme: String, CaseIterable, Identifiable, Sendable {
    case clubhouse, midnight, aubergine, graphite, parchment, nordic

    public var id: String { rawValue }
    public static let `default`: AppTheme = .clubhouse

    /// Every case is one of the shared, audited presets.
    public var feltTheme: FeltTheme {
        switch self {
        case .clubhouse: .clubhouse
        case .midnight: .midnight
        case .aubergine: .aubergine
        case .graphite: .graphite
        case .parchment: .parchment
        case .nordic: .nordic
        }
    }

    public static let catalog = ThemeCatalog(themes: allCases.map(\.feltTheme), defaultID: AppTheme.default.rawValue)

    public var name: String { feltTheme.localizedName }
    public var subtitle: String { feltTheme.localizedSubtitle }
    public var colorScheme: ColorScheme { feltTheme.colorScheme }
    public var titleDesign: Font.Design { feltTheme.titleDesign.fontDesign }
    public var motif: String { feltTheme.cardBackMotif }

    public static func resolve(_ rawValue: String?) -> AppTheme {
        rawValue.flatMap(AppTheme.init(rawValue:)) ?? .default
    }
}

extension FeltTheme {
    public init(_ style: AppTheme) { self = style.feltTheme }
    public var style: AppTheme { AppTheme.resolve(id) }

    // Swatch names used by the palette audit and older call sites.
    public var top: ThemeSwatch { palette.top }
    public var mid: ThemeSwatch { palette.mid }
    public var base: ThemeSwatch { palette.base }
    public var panelSwatch: ThemeSwatch { palette.panel }
    public var primary: ThemeSwatch { palette.primary }
    public var secondary: ThemeSwatch { palette.secondary }
    public var muted: ThemeSwatch { palette.muted }
    public var accentSwatch: ThemeSwatch { palette.accent }
    public var onAccentSwatch: ThemeSwatch { palette.onAccent }
    public var errorSwatch: ThemeSwatch { palette.error }
    public var warningSwatch: ThemeSwatch { palette.warning }
    public var successSwatch: ThemeSwatch { palette.success }
    public var back: ThemeSwatch { palette.cardBack }
    public var backInk: ThemeSwatch { palette.cardBackInk }
}

extension EnvironmentValues {
    public var tableTheme: TableTheme {
        get { feltTheme }
        set { feltTheme = newValue }
    }
}

typealias ThemeBackdrop = FeltBackdropView

extension View {
    /// Keeping identity stable is essential: changing a theme must not recreate
    /// the lobby's game model or the online coordinator stored below this modifier.
    public func appAppearance() -> some View {
        feltAppearance(AppTheme.catalog, storageKey: SettingsKeys.appTheme)
    }

    func themeNavigationChrome() -> some View { feltNavigationChrome() }
}

extension Suit {
    public enum Palette { case cardFace, felt }

    public func color(on palette: Palette, theme: TableTheme = TableTheme(.default)) -> Color {
        let ink: FeltTheme.SuitInk = (self == .hearts || self == .diamonds) ? .red : .black
        return theme.suitColor(ink, onCardFace: palette == .cardFace)
    }
}
