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

    // MARK: - Couleurs fondamentales Selenized officielles (Light / Dark)

    // bg_0 : #FBF3DB en clair / #103C48 en sombre
    static let backgroundPair = ColorPair(
        light: (251, 243, 219, 1.0),
        dark:  (16, 60, 72, 1.0)
    )
    static var backgroundNS: NSColor { backgroundPair.nsColor }

    // Signature Rouge Selenized (#D2212D / #FA5750)
    static let olivettiRedPair = ColorPair(
        light: (210, 33, 45, 1.0),
        dark:  (250, 87, 80, 1.0)
    )
    static var olivettiRedNS: NSColor { olivettiRedPair.nsColor }
    static var olivettiRed: Color { olivettiRedPair.color }

    // fg_0 : #53676D en clair / #ADBCBC en sombre
    static let textPair = ColorPair(
        light: (83, 103, 109, 1.0),
        dark:  (173, 188, 188, 1.0)
    )
    static var textNS: NSColor { textPair.nsColor }

    // Encre secondaire calibrée entre fg_0 et dim_0
    static let secondaryTextPair = ColorPair(
        light: (112, 128, 130, 1.0),
        dark:  (142, 162, 165, 1.0)
    )
    static var secondaryTextNS: NSColor { secondaryTextPair.nsColor }

    // dim_0 : #909995 en clair / #72898F en sombre
    static let syntaxPair = ColorPair(
        light: (144, 153, 149, 1.0),
        dark:  (114, 137, 143, 1.0)
    )
    static var syntaxNS: NSColor { syntaxPair.nsColor }

    // fg_1 : #3A4D53 en clair / #CAD8D9 en sombre
    static let accentPair = ColorPair(
        light: (58, 77, 83, 1.0),
        dark:  (202, 216, 217, 1.0)
    )
    static var accentNS: NSColor { accentPair.nsColor }

    // MARK: - Tokens sémantiques : Sélection, Surlignage & Citations

    // Sélection de texte (contrastée sur #FBF3DB et #103C48)
    static let selectionFillPair = ColorPair(
        light: (0, 114, 212, 0.28),
        dark:  (65, 199, 185, 0.38)
    )
    static var selectionFillNS: NSColor { selectionFillPair.nsColor }

    // Surlignage ==texte== et <mark>
    static let highlightFillPair = ColorPair(
        light: (219, 179, 45, 0.38),
        dark:  (219, 179, 45, 0.34)
    )
    static var highlightFillNS: NSColor { highlightFillPair.nsColor }

    static let highlightTextPair = ColorPair(
        light: (58, 77, 83, 1.0),
        dark:  (251, 243, 219, 1.0)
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

    // Liens Markdown (bleu Selenized identique au H6)
    static let linkPair = codeCallPair
    static var linkNS: NSColor { linkPair.nsColor }

    // MARK: - Blocs, surfaces & filets

    // bg_1 : #ECE3CC en clair / #184956 en sombre
    static let codeFillPair = ColorPair(
        light: (236, 227, 204, 0.92),
        dark:  (24, 73, 86, 0.95)
    )
    static var codeFillNS: NSColor { codeFillPair.nsColor }

    // fg_1 : #3A4D53 en clair / #CAD8D9 en sombre
    static let codeTextPair = ColorPair(
        light: (58, 77, 83, 1.0),
        dark:  (202, 216, 217, 1.0)
    )
    static var codeTextNS: NSColor { codeTextPair.nsColor }

    // bg_2 : #D5CDB6 en clair / #2D5B69 en sombre
    static let borderPair = ColorPair(
        light: (213, 205, 182, 1.0),
        dark:  (45, 91, 105, 1.0)
    )
    static var borderNS: NSColor { borderPair.nsColor }
    static var ruleNS: NSColor { borderPair.nsColor }

    // MARK: - Tableaux

    static let tableHeaderFillPair = ColorPair(
        light: (236, 227, 204, 0.88),
        dark:  (24, 73, 86, 0.90)
    )
    static var tableHeaderFillNS: NSColor { tableHeaderFillPair.nsColor }

    static let tableAlternatingRowPair = ColorPair(
        light: (236, 227, 204, 0.45),
        dark:  (24, 73, 86, 0.42)
    )
    static var tableAlternatingRowNS: NSColor { tableAlternatingRowPair.nsColor }

    static let tableInnerGridPair = ColorPair(
        light: (213, 205, 182, 0.85),
        dark:  (45, 91, 105, 0.85)
    )
    static var tableInnerGridNS: NSColor { tableInnerGridPair.nsColor }

    // MARK: - Coloration syntaxique Selenized (accents CIELAB équilibrés)

    static let codeAttributePair = ColorPair(light: (194, 93, 30, 1.0),  dark: (237, 134, 73, 1.0))  // Orange
    static let codeStringPair    = ColorPair(light: (72, 145, 0, 1.0),   dark: (117, 185, 56, 1.0))  // Green
    static let codeNumberPair    = ColorPair(light: (202, 72, 152, 1.0), dark: (242, 117, 190, 1.0)) // Magenta
    static let codeTypePair      = ColorPair(light: (173, 137, 0, 1.0),  dark: (219, 179, 45, 1.0))  // Yellow
    static let codeCallPair      = ColorPair(light: (0, 114, 212, 1.0),  dark: (70, 149, 247, 1.0))  // Blue
    static let codePropertyPair  = ColorPair(light: (0, 156, 143, 1.0),  dark: (65, 199, 185, 1.0))  // Cyan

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

    // Fond des panneaux latéraux : suit l'apparence système macOS (clair / sombre)
    static let sidebarBackgroundPair = ColorPair(
        light: (236, 227, 204, 1.0),
        dark:  (24, 73, 86, 1.0)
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
        light: NSColor(srgbRed: 236.0 / 255.0, green: 227.0 / 255.0, blue: 204.0 / 255.0, alpha: 0.96),
        dark: NSColor(srgbRed: 24.0 / 255.0, green: 73.0 / 255.0, blue: 86.0 / 255.0, alpha: 0.96)
    )

    static let floatingBarBorder = dynamicColor(
        light: NSColor(srgbRed: 210.0 / 255.0, green: 33.0 / 255.0, blue: 45.0 / 255.0, alpha: 0.55),
        dark: NSColor(srgbRed: 250.0 / 255.0, green: 87.0 / 255.0, blue: 80.0 / 255.0, alpha: 0.60)
    )

    /// Fond translucide natif macOS (floute ce qui est derrière la fenêtre, sans teinte Selenized)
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
