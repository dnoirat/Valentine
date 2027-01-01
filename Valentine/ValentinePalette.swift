import SwiftUI
import AppKit

enum ValentinePalette {
    // MARK: - Paire chromatique unifiée (AppKit + SwiftUI + CSS auto-généré)

    struct ColorPair {
        let light: NSColor
        let dark: NSColor

        init(
            light: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat),
            dark: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat)
        ) {
            self.light = NSColor(srgbRed: light.r / 255.0, green: light.g / 255.0, blue: light.b / 255.0, alpha: light.a)
            self.dark = NSColor(srgbRed: dark.r / 255.0, green: dark.g / 255.0, blue: dark.b / 255.0, alpha: dark.a)
        }

        init(light: NSColor, dark: NSColor) {
            self.light = light
            self.dark = dark
        }

        var nsColor: NSColor {
            NSColor(name: nil) { appearance in
                switch ValentineTypographySettings.shared.themeMode {
                case .light:
                    return light
                case .dark:
                    return dark
                case .automatic:
                    let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    return isDark ? dark : light
                }
            }
        }

        var color: Color {
            Color(nsColor: nsColor)
        }

        var cssLight: String { Self.cssString(from: light) }
        var cssDark: String { Self.cssString(from: dark) }

        func css(isDark: Bool) -> String {
            isDark ? cssDark : cssLight
        }

        private static func cssString(from nsColor: NSColor) -> String {
            let srgb = nsColor.usingColorSpace(.sRGB) ?? nsColor
            let r = Int(round(srgb.redComponent * 255.0))
            let g = Int(round(srgb.greenComponent * 255.0))
            let b = Int(round(srgb.blueComponent * 255.0))
            let a = srgb.alphaComponent
            if a >= 0.999 {
                return String(format: "#%02X%02X%02X", r, g, b)
            }
            return String(format: "rgba(%d, %d, %d, %.2f)", r, g, b, a)
        }
    }

    // MARK: - Helpers rétrocompatibles

    static func dynamicNSColor(light: NSColor, dark: NSColor) -> NSColor {
        ColorPair(light: light, dark: dark).nsColor
    }

    static func dynamicColor(light: NSColor, dark: NSColor) -> Color {
        ColorPair(light: light, dark: dark).color
    }

    // MARK: - Couleurs fondamentales Rosé Pine Dawn (Light) / Main (Dark)

    // Base : #FAF4ED en clair / #191724 en sombre
    static let backgroundPair = ColorPair(
        light: (250, 244, 237, 1.0),
        dark:  (25, 23, 36, 1.0)
    )
    static var backgroundNS: NSColor { backgroundPair.nsColor }

    // Signature Love (Rosé Pine) : #B4637A en clair / #EB6F92 en sombre
    static let olivettiRedPair = ColorPair(
        light: (180, 99, 122, 1.0),
        dark:  (235, 111, 146, 1.0)
    )
    static var olivettiRedNS: NSColor { olivettiRedPair.nsColor }
    static var olivettiRed: Color { olivettiRedPair.color }

    // Text : #575279 en clair / #E0DEF4 en sombre
    static let textPair = ColorPair(
        light: (87, 82, 121, 1.0),
        dark:  (224, 222, 244, 1.0)
    )
    static var textNS: NSColor { textPair.nsColor }

    // Subtle : #797593 en clair / #908CAA en sombre
    static let secondaryTextPair = ColorPair(
        light: (121, 117, 147, 1.0),
        dark:  (144, 140, 170, 1.0)
    )
    static var secondaryTextNS: NSColor { secondaryTextPair.nsColor }

    // Muted : #9893A5 en clair / #6E6A86 en sombre
    static let syntaxPair = ColorPair(
        light: (152, 147, 165, 1.0),
        dark:  (110, 106, 134, 1.0)
    )
    static var syntaxNS: NSColor { syntaxPair.nsColor }

    // Encre accentuée : #403D52 en clair / #F2F0FF en sombre
    static let accentPair = ColorPair(
        light: (64, 61, 82, 1.0),
        dark:  (242, 240, 255, 1.0)
    )
    static var accentNS: NSColor { accentPair.nsColor }

    // MARK: - Tokens sémantiques : Sélection, Surlignage & Citations

    // Sélection de texte (Highlight Med teinté doux)
    static let selectionFillPair = ColorPair(
        light: (215, 130, 126, 0.24),
        dark:  (235, 188, 186, 0.28)
    )
    static var selectionFillNS: NSColor { selectionFillPair.nsColor }

    // Surlignage ==texte== et <mark> (Gold : #EA9D34 / #F6C177)
    static let highlightFillPair = ColorPair(
        light: (234, 157, 52, 0.26),
        dark:  (246, 193, 119, 0.28)
    )
    static var highlightFillNS: NSColor { highlightFillPair.nsColor }

    static let highlightTextPair = ColorPair(
        light: (87, 82, 121, 1.0),
        dark:  (250, 244, 237, 1.0)
    )
    static var highlightTextNS: NSColor { highlightTextPair.nsColor }

    // Barres verticales de citation imbriquées (niveau 1 à 6 -> couleurs H1 à H6)
    static func blockquoteBarNS(forLevel level: Int) -> NSColor {
        headingNS(for: min(max(1, level), 6))
    }

    static let blockquoteBarPair = syntaxPair
    static var blockquoteBarNS: NSColor { blockquoteBarPair.nsColor }

    // Marqueurs de listes à puces et numérotées (niveau 1 à 6 -> couleurs H1 à H6)
    static func listMarkerNS(forLevel level: Int) -> NSColor {
        headingNS(for: min(max(1, level), 6))
    }

    // Liens Markdown (Foam : #56949F / #9CCFD8)
    static let linkPair = codeCallPair
    static var linkNS: NSColor { linkPair.nsColor }

    // MARK: - Blocs, surfaces & filets

    // Surface / Overlay : #F2E9E1 en clair / #1F1D2E en sombre
    static let codeFillPair = ColorPair(
        light: (242, 233, 225, 0.94),
        dark:  (31, 29, 46, 0.96)
    )
    static var codeFillNS: NSColor { codeFillPair.nsColor }

    // Text
    static let codeTextPair = ColorPair(
        light: (87, 82, 121, 1.0),
        dark:  (224, 222, 244, 1.0)
    )
    static var codeTextNS: NSColor { codeTextPair.nsColor }

    // Highlight Med : #DFDAD9 en clair / #403D52 en sombre
    static let borderPair = ColorPair(
        light: (223, 218, 217, 1.0),
        dark:  (64, 61, 82, 1.0)
    )
    static var borderNS: NSColor { borderPair.nsColor }
    static var ruleNS: NSColor { borderPair.nsColor }

    // MARK: - Tableaux

    static let tableHeaderFillPair = ColorPair(
        light: (242, 233, 225, 0.92),
        dark:  (31, 29, 46, 0.94)
    )
    static var tableHeaderFillNS: NSColor { tableHeaderFillPair.nsColor }

    static let tableAlternatingRowPair = ColorPair(
        light: (242, 233, 225, 0.48),
        dark:  (31, 29, 46, 0.48)
    )
    static var tableAlternatingRowNS: NSColor { tableAlternatingRowPair.nsColor }

    static let tableInnerGridPair = ColorPair(
        light: (223, 218, 217, 0.88),
        dark:  (64, 61, 82, 0.88)
    )
    static var tableInnerGridNS: NSColor { tableInnerGridPair.nsColor }

    // MARK: - Coloration syntaxique Rosé Pine Dawn / Main

    static let codeAttributePair = ColorPair(light: (215, 130, 126, 1.0), dark: (235, 188, 186, 1.0)) // Rose
    static let codeStringPair    = ColorPair(light: (40, 105, 131, 1.0),  dark: (49, 116, 143, 1.0))  // Pine
    static let codeNumberPair    = ColorPair(light: (144, 122, 169, 1.0), dark: (196, 167, 231, 1.0)) // Iris
    static let codeTypePair      = ColorPair(light: (234, 157, 52, 1.0),  dark: (246, 193, 119, 1.0)) // Gold
    static let codeCallPair      = ColorPair(light: (86, 148, 159, 1.0),  dark: (156, 207, 216, 1.0)) // Foam
    static let codePropertyPair  = ColorPair(light: (180, 99, 122, 1.0),  dark: (235, 111, 146, 1.0)) // Love

    static var codeAttributeNS: NSColor { codeAttributePair.nsColor }
    static var codeStringNS: NSColor    { codeStringPair.nsColor }
    static var codeNumberNS: NSColor    { codeNumberPair.nsColor }
    static var codeTypeNS: NSColor      { codeTypePair.nsColor }
    static var codeCallNS: NSColor      { codeCallPair.nsColor }
    static var codePropertyNS: NSColor  { codePropertyPair.nsColor }

    // MARK: - Couleurs des titres H1 à H6

    static func headingPair(for level: Int) -> ColorPair {
        switch level {
        case 1: return olivettiRedPair
        case 2: return accentPair
        case 3: return accentPair
        case 4: return textPair
        case 5: return secondaryTextPair
        default: return secondaryTextPair
        }
    }

    static func headingNS(for level: Int) -> NSColor {
        headingPair(for: level).nsColor
    }

    static func headingHex(for level: Int, isDark: Bool) -> String {
        headingPair(for: level).css(isDark: isDark)
    }

    // MARK: - Interfaces SwiftUI (barre flottante, réglages, inspecteurs)

    // Fond des panneaux latéraux : Surface (#F2E9E1 / #1F1D2E)
    static let sidebarBackgroundPair = ColorPair(
        light: (242, 233, 225, 1.0),
        dark:  (31, 29, 46, 1.0)
    )
    static var sidebarBackgroundNS: NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? sidebarBackgroundPair.dark : sidebarBackgroundPair.light
        }
    }
    static var sidebarBackground: Color {
        Color(nsColor: sidebarBackgroundNS)
    }

    static var accent: Color { accentPair.color }
    static let accentLight = Color(nsColor: accentPair.light)
    static let accentDark = Color(nsColor: accentPair.dark)

    static func accent(for scheme: ColorScheme) -> Color {
        scheme == .dark ? accentDark : accentLight
    }

    static let floatingBarBackground = dynamicColor(
        light: NSColor(srgbRed: 242.0 / 255.0, green: 233.0 / 255.0, blue: 225.0 / 255.0, alpha: 0.96),
        dark: NSColor(srgbRed: 31.0 / 255.0, green: 29.0 / 255.0, blue: 46.0 / 255.0, alpha: 0.96)
    )

    static let floatingBarBorder = dynamicColor(
        light: NSColor(srgbRed: 180.0 / 255.0, green: 99.0 / 255.0, blue: 122.0 / 255.0, alpha: 0.55),
        dark: NSColor(srgbRed: 235.0 / 255.0, green: 111.0 / 255.0, blue: 146.0 / 255.0, alpha: 0.60)
    )

    /// Fond translucide natif macOS (floute ce qui est derrière la fenêtre, sans teinte)
    struct NativeSidebarBackground: NSViewRepresentable {
        func makeNSView(context: Context) -> NSVisualEffectView {
            let view = NSVisualEffectView()
            view.material = .sidebar
            view.blendingMode = .behindWindow
            view.state = .followsWindowActiveState
            return view
        }

        func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
            nsView.material = .sidebar
            nsView.blendingMode = .behindWindow
        }
    }

    // MARK: - Champs de saisie SwiftUI unifiés

    enum TextFieldVariant {
        /// Champs compacts de panneau (ex. objectif dans ValentineGoalsTabView)
        case control
        /// Champs d'édition en ligne (création / renommage dans le volet gauche)
        case inline
    }

    struct TextFieldStyleModifier: ViewModifier {
        let variant: TextFieldVariant
        let isFocused: Bool
        let isEnabled: Bool
        var accentColor: Color = .accentColor

        private var cornerRadius: CGFloat {
            switch variant {
            case .control: return 6
            case .inline:  return 4
            }
        }

        private var fillColor: Color {
            switch variant {
            case .control:
                return Color.primary.opacity(0.07)
            case .inline:
                return Color(nsColor: .textBackgroundColor)
            }
        }

        private var strokeColor: Color {
            switch variant {
            case .control:
                return isFocused ? accentColor.opacity(0.75) : .clear
            case .inline:
                return accentColor.opacity(0.8)
            }
        }

        func body(content: Content) -> some View {
            content
                .textFieldStyle(.plain)
                .foregroundStyle(isEnabled ? .primary : .secondary)
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(fillColor)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(strokeColor, lineWidth: 1)
                )
        }
    }

    // MARK: - Propriétés CSS dérivées automatiquement (Aperçu WKWebView & Export HTML)

    static var backgroundHexLight: String      { backgroundPair.cssLight }
    static var backgroundHexDark: String       { backgroundPair.cssDark }
    static var textHexLight: String            { textPair.cssLight }
    static var textHexDark: String             { textPair.cssDark }
    static var secondaryTextHexLight: String   { secondaryTextPair.cssLight }
    static var secondaryTextHexDark: String    { secondaryTextPair.cssDark }
    static var accentHexLight: String          { accentPair.cssLight }
    static var accentHexDark: String           { accentPair.cssDark }
    static var borderCSSLight: String          { borderPair.cssLight }
    static var borderCSSDark: String           { borderPair.cssDark }
    static var surfaceCSSLight: String         { codeFillPair.cssLight }
    static var surfaceCSSDark: String          { codeFillPair.cssDark }
    static var tableHeaderCSSLight: String     { tableHeaderFillPair.cssLight }
    static var tableHeaderCSSDark: String      { tableHeaderFillPair.cssDark }
    static var tableEvenRowCSSLight: String    { tableAlternatingRowPair.cssLight }
    static var tableEvenRowCSSDark: String     { tableAlternatingRowPair.cssDark }
    static var highlightFillCSSLight: String   { highlightFillPair.cssLight }
    static var highlightFillCSSDark: String    { highlightFillPair.cssDark }
    static var highlightTextCSSLight: String   { highlightTextPair.cssLight }
    static var highlightTextCSSDark: String    { highlightTextPair.cssDark }
    static var linkCSSLight: String            { linkPair.cssLight }
    static var linkCSSDark: String             { linkPair.cssDark }

    static func accentHex(isDark: Bool) -> String {
        accentPair.css(isDark: isDark)
    }

    // MARK: - Palette d'impression (Export PDF A4)

    enum Print {
        static let accentNS = NSColor(calibratedWhite: 0.34, alpha: 1.0)
        static let inkNS = NSColor(calibratedRed: 0.102, green: 0.102, blue: 0.110, alpha: 1.0)
        static let secondaryNS = NSColor(calibratedWhite: 0.38, alpha: 1.0)
        static let codeFillNS = NSColor(calibratedRed: 0.969, green: 0.965, blue: 0.953, alpha: 1.0)
        static let codeBorderNS = NSColor(calibratedWhite: 0.84, alpha: 1.0)
        static let inlineCodeFillNS = NSColor(calibratedWhite: 0.93, alpha: 1.0)
        static let highlightFillNS = NSColor(calibratedRed: 1.0, green: 0.94, blue: 0.30, alpha: 0.85)
        static let tableHeaderFillNS = NSColor(calibratedWhite: 0.945, alpha: 1.0)
        static let tableEvenRowFillNS = NSColor(calibratedWhite: 0.98, alpha: 1.0)
        static let tableGridNS = NSColor(calibratedWhite: 0.80, alpha: 1.0)
    }
}

extension View {
    func valentineTextFieldChrome(
        _ variant: ValentinePalette.TextFieldVariant = .control,
        isFocused: Bool = false,
        isEnabled: Bool = true,
        accentColor: Color = .accentColor
    ) -> some View {
        modifier(
            ValentinePalette.TextFieldStyleModifier(
                variant: variant,
                isFocused: isFocused,
                isEnabled: isEnabled,
                accentColor: accentColor
            )
        )
    }
}

