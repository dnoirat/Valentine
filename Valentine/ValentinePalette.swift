import SwiftUI
import AppKit

enum ValentinePalette {
    // MARK: - Helpers dynamiques Light / Dark

    static func dynamicNSColor(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? dark : light
        }
    }

    static func dynamicColor(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: dynamicNSColor(light: light, dark: dark))
    }

    // MARK: - Couleurs fondamentales de l'éditeur

    static let backgroundNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.969, green: 0.953, blue: 0.910, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.110, green: 0.098, blue: 0.090, alpha: 1.0)
    )

    static let textNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.106, green: 0.102, blue: 0.094, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.929, green: 0.910, blue: 0.875, alpha: 1.0)
    )

    static let secondaryTextNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.412, green: 0.396, blue: 0.373, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.635, green: 0.612, blue: 0.576, alpha: 1.0)
    )

    static let syntaxNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.361, green: 0.345, blue: 0.322, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.680, green: 0.655, blue: 0.616, alpha: 1.0)
    )

    static let accentNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 1.0)
    )

    // MARK: - Blocs, surlignages & filets

    static let codeFillNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.065),
        dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.12)
    )

    static let highlightFillNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.14),
        dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.24)
    )

    static let borderNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.28),
        dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.36)
    )

    static var ruleNS: NSColor {
        accentNS.withAlphaComponent(0.85)
    }

    // MARK: - Tableaux

    static let tableHeaderFillNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.08),
        dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.15)
    )

    static let tableAlternatingRowNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.106, green: 0.102, blue: 0.094, alpha: 0.025),
        dark: NSColor(calibratedRed: 0.929, green: 0.910, blue: 0.875, alpha: 0.035)
    )

    static let tableInnerGridNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.22),
        dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.28)
    )

    // MARK: - Coloration syntaxique des blocs de code

    static let codeAttributeNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.62, green: 0.16, blue: 0.24, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.92, green: 0.54, blue: 0.48, alpha: 1.0)
    )

    static let codeStringNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.72, green: 0.34, blue: 0.08, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.96, green: 0.68, blue: 0.34, alpha: 1.0)
    )

    static let codeNumberNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.14, green: 0.45, blue: 0.65, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.45, green: 0.78, blue: 0.92, alpha: 1.0)
    )

    static let codeTypeNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.48, green: 0.22, blue: 0.62, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.82, green: 0.62, blue: 0.94, alpha: 1.0)
    )

    static let codeCallNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.12, green: 0.46, blue: 0.42, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.42, green: 0.76, blue: 0.68, alpha: 1.0)
    )

    static let codePropertyNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.24, green: 0.36, blue: 0.64, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.64, green: 0.74, blue: 0.96, alpha: 1.0)
    )

    // MARK: - Interfaces SwiftUI (barre flottante, réglages, inspecteurs)

    static let accent = Color(nsColor: accentNS)
    static let accentLight = Color(red: 0.85, green: 0.18, blue: 0.16)
    static let accentDark = Color(red: 0.949, green: 0.267, blue: 0.239)

    static let floatingBarBackground = dynamicColor(
        light: NSColor(calibratedRed: 0.969, green: 0.953, blue: 0.910, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.145, green: 0.129, blue: 0.118, alpha: 1.0)
    )

    static let floatingBarBorder = dynamicColor(
        light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.35),
        dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.42)
    )

    static func accent(for scheme: ColorScheme) -> Color {
        scheme == .dark ? accentDark : accentLight
    }

    
    // MARK: - Valeurs Hexadécimales & RGBA (Aperçu WKWebView & Export HTML)

        static let backgroundHexLight = "#F7F3E8"
        static let backgroundHexDark = "#1C1917"

        static let textHexLight = "#1B1A18"
        static let textHexDark = "#EDE8DF"

        static let secondaryTextHexLight = "#69655F"
        static let secondaryTextHexDark = "#A29C93"

        static let accentHexLight = "#D92E29"
        static let accentHexDark = "#F2443D"

        static let borderCSSLight = "rgba(217, 46, 41, 0.28)"
        static let borderCSSDark = "rgba(242, 68, 61, 0.36)"

        static let surfaceCSSLight = "rgba(217, 46, 41, 0.065)"
        static let surfaceCSSDark = "rgba(242, 68, 61, 0.12)"

        static let tableHeaderCSSLight = "rgba(217, 46, 41, 0.08)"
        static let tableHeaderCSSDark = "rgba(242, 68, 61, 0.15)"

        static let tableEvenRowCSSLight = "rgba(27, 26, 24, 0.025)"
        static let tableEvenRowCSSDark = "rgba(237, 232, 223, 0.035)"

        static let highlightFillCSSLight = "rgba(217, 46, 41, 0.14)"
        static let highlightFillCSSDark = "rgba(242, 68, 61, 0.24)"

        static func accentHex(isDark: Bool) -> String {
            isDark ? accentHexDark : accentHexLight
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
