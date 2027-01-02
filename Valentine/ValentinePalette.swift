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

        /// Enrobe une couleur sémantique macOS en résolvant sa variante claire et sombre
        init(system color: NSColor) {
            var resolvedLight = color
            var resolvedDark = color
            if let aqua = NSAppearance(named: .aqua) {
                aqua.performAsCurrentDrawingAppearance {
                    resolvedLight = color.usingColorSpace(.sRGB) ?? color
                }
            }
            if let darkAqua = NSAppearance(named: .darkAqua) {
                darkAqua.performAsCurrentDrawingAppearance {
                    resolvedDark = color.usingColorSpace(.sRGB) ?? color
                }
            }
            self.light = resolvedLight
            self.dark = resolvedDark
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

    // MARK: - Couleurs fondamentales natives macOS

    // Fond de l'éditeur (natif pur, ou légèrement adouci pour réduire la fatigue visuelle)
        static let eyeComfortLightNS = NSColor(srgbRed: 246/255, green: 244/255, blue: 239/255, alpha: 1.0) // #F6F4EF
    static let eyeComfortDarkNS = NSColor(srgbRed: 43/255, green: 43/255, blue: 46/255, alpha: 1.0) // #2B2B2E
    
        static var backgroundPair: ColorPair {
            if ValentineTypographySettings.shared.isEyeComfortEnabled {
                return ColorPair(light: eyeComfortLightNS, dark: eyeComfortDarkNS)
            }
            return ColorPair(system: .textBackgroundColor)
        }
        static var backgroundNS: NSColor { backgroundPair.nsColor }

    // Accent système macOS (mis à jour en direct si l'utilisateur change de couleur)
        static var accentNS: NSColor { NSColor.controlAccentColor }
        static var olivettiRedNS: NSColor { NSColor.controlAccentColor }
        static var olivettiRed: Color { Color(nsColor: .controlAccentColor) }
        static var linkNS: NSColor { NSColor.controlAccentColor }
    
    // Texte principal (natif pur, ou légèrement adouci en mode sombre pour réduire la fatigue visuelle)
        static let eyeComfortDarkTextNS = NSColor(srgbRed: 224/255, green: 224/255, blue: 228/255, alpha: 1.0) // #E0E0E4

        static var textPair: ColorPair {
            if ValentineTypographySettings.shared.isEyeComfortEnabled {
                let nativeLight = ColorPair(system: .labelColor).light
                return ColorPair(light: nativeLight, dark: eyeComfortDarkTextNS)
            }
            return ColorPair(system: .labelColor)
        }
        static var textNS: NSColor { textPair.nsColor }

    // Encre accentuée alignée sur l'accent système
    static let accentPair = ColorPair(system: .controlAccentColor)

    // Texte secondaire
    static let secondaryTextPair = ColorPair(system: .secondaryLabelColor)
    static var secondaryTextNS: NSColor { secondaryTextPair.nsColor }

    // Syntaxe Markdown discrète
    static let syntaxPair = ColorPair(system: .tertiaryLabelColor)
    static var syntaxNS: NSColor { syntaxPair.nsColor }

    // MARK: - Tokens sémantiques : Sélection, Surlignage & Citations

    // Sélection de texte native
    static let selectionFillPair = ColorPair(system: .selectedTextBackgroundColor)
    static var selectionFillNS: NSColor { selectionFillPair.nsColor }

    // Surlignage ==texte== et <mark> (jaune système doux)
    static let highlightFillPair = ColorPair(
        light: NSColor.systemYellow.withAlphaComponent(0.32),
        dark:  NSColor.systemYellow.withAlphaComponent(0.28)
    )
    static var highlightFillNS: NSColor { highlightFillPair.nsColor }

    static let highlightTextPair = ColorPair(system: .labelColor)
    static var highlightTextNS: NSColor { highlightTextPair.nsColor }

    // Dégradé progressif commun (niveau 1 = noir/blanc -> niveau 6 = gris clair)
    private static func progressiveInkAlpha(forLevel level: Int) -> CGFloat {
        switch min(max(1, level), 6) {
        case 1: return 1.00  // Noir (ou blanc en mode sombre)
        case 2: return 0.60
        case 3: return 0.50
        case 4: return 0.35
        case 5: return 0.20
        default: return 0.14 // Gris très clair
        }
    }

    // Barres verticales de citation imbriquées (dégradé de la couleur système en direct)
        static func blockquoteBarNS(forLevel level: Int) -> NSColor {
            NSColor.controlAccentColor.withAlphaComponent(progressiveInkAlpha(forLevel: level))
        }

    static let blockquoteBarPair = syntaxPair
    static var blockquoteBarNS: NSColor { blockquoteBarPair.nsColor }

    // Marqueurs de listes à puces et numérotées
    static func listMarkerNS(forLevel level: Int) -> NSColor {
        textNS.withAlphaComponent(progressiveInkAlpha(forLevel: level))
    }

    // Liens Markdown natifs
    static let linkPair = ColorPair(system: .linkColor)

    // MARK: - Blocs, surfaces & filets

    // Fond de bloc de code
    static let codeFillPair = ColorPair(system: .quaternaryLabelColor)
    static var codeFillNS: NSColor { codeFillPair.nsColor }

    static let codeTextPair = ColorPair(system: .labelColor)
    static var codeTextNS: NSColor { codeTextPair.nsColor }

    // Séparateurs natifs
    static let borderPair = ColorPair(system: .separatorColor)
    static var borderNS: NSColor { borderPair.nsColor }
    static var ruleNS: NSColor { borderPair.nsColor }

    // MARK: - Tableaux

    // Fond d'en-tête légèrement renforcé pour bien le détacher du corps
    static let tableHeaderFillPair = ColorPair(
        light: NSColor.labelColor.withAlphaComponent(0.07),
        dark:  NSColor.labelColor.withAlphaComponent(0.11)
    )
    static var tableHeaderFillNS: NSColor { tableHeaderFillPair.nsColor }

    static let tableAlternatingRowPair = ColorPair(
        light: NSColor.labelColor.withAlphaComponent(0.03),
        dark:  NSColor.labelColor.withAlphaComponent(0.04)
    )
    static var tableAlternatingRowNS: NSColor { tableAlternatingRowPair.nsColor }

    static let tableInnerGridPair = ColorPair(system: .separatorColor)
    static var tableInnerGridNS: NSColor { tableInnerGridPair.nsColor }

    // MARK: - Coloration syntaxique native macOS

    static let codeAttributePair = ColorPair(system: .systemPurple)
    static let codeStringPair    = ColorPair(system: .systemGreen)
    static let codeNumberPair    = ColorPair(system: .systemBlue)
    static let codeTypePair      = ColorPair(system: .systemOrange)
    static let codeCallPair      = ColorPair(system: .systemTeal)
    static let codePropertyPair  = ColorPair(system: .systemPink)

    static var codeAttributeNS: NSColor { codeAttributePair.nsColor }
    static var codeStringNS: NSColor    { codeStringPair.nsColor }
    static var codeNumberNS: NSColor    { codeNumberPair.nsColor }
    static var codeTypeNS: NSColor      { codeTypePair.nsColor }
    static var codeCallNS: NSColor      { codeCallPair.nsColor }
    static var codePropertyNS: NSColor  { codePropertyPair.nsColor }

    // MARK: - Couleurs des titres H1 à H6

    static func headingPair(for level: Int) -> ColorPair {
        switch level {
        case 1, 2, 3, 4: return textPair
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

    static let sidebarBackgroundPair = ColorPair(system: .windowBackgroundColor)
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

    static let floatingBarBackground = Color(nsColor: .windowBackgroundColor).opacity(0.95)
    static let floatingBarBorder = Color(nsColor: .separatorColor)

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

    private static func liveAccentHex(isDark: Bool) -> String {
            let appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
            var resolved = NSColor.controlAccentColor
            appearance?.performAsCurrentDrawingAppearance {
                resolved = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? NSColor.controlAccentColor
            }
            let r = Int(round(resolved.redComponent * 255.0))
            let g = Int(round(resolved.greenComponent * 255.0))
            let b = Int(round(resolved.blueComponent * 255.0))
            return String(format: "#%02X%02X%02X", r, g, b)
        }

        static var accentHexLight: String { liveAccentHex(isDark: false) }
        static var accentHexDark: String  { liveAccentHex(isDark: true) }
        static var linkCSSLight: String   { liveAccentHex(isDark: false) }
        static var linkCSSDark: String    { liveAccentHex(isDark: true) }

        static func accentHex(isDark: Bool) -> String {
            liveAccentHex(isDark: isDark)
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
