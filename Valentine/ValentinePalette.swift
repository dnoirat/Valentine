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

    // MARK: - Couleurs fondamentales de l'éditeur (Variante Stoic — Papier & Graphite)

    // Papier albâtre (#FAF9F6) en clair / Noir charbon (#141413) en sombre
    static let backgroundNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.980, green: 0.976, blue: 0.965, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.078, green: 0.078, blue: 0.075, alpha: 1.0)
    )
    
    // Signature Rouge Olivetti (#D92E29 en clair / #F2443D en sombre)
        static let olivettiRedNS = dynamicNSColor(
            light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 1.0),
            dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 1.0)
        )
        static let olivettiRed = Color(nsColor: olivettiRedNS)

    // Encre profonde (#1A1A19) en clair / Craie douce (#ECEAE4) en sombre
    static let textNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.102, green: 0.102, blue: 0.098, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.925, green: 0.918, blue: 0.894, alpha: 1.0)
    )

    // Encre secondaire (#5E5D59) en clair / Gris pierre (#96948E) en sombre
    static let secondaryTextNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.369, green: 0.365, blue: 0.349, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.588, green: 0.580, blue: 0.557, alpha: 1.0)
    )

    // Syntaxe Markdown discrète (#7A7872) en clair / (#73716C) en sombre
    static let syntaxNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.478, green: 0.471, blue: 0.447, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.451, green: 0.443, blue: 0.424, alpha: 1.0)
    )

    // Accent Graphite monochrome (#242422 en clair / #E6E4DE en sombre)
    static let accentNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.141, green: 0.141, blue: 0.133, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.902, green: 0.894, blue: 0.871, alpha: 1.0)
    )
    
    // MARK: - Atténuation de l'éblouissement (Mode clair)

        // Papier albâtre standard (#FAF9F6) -> Papier chaud anti-éblouissement (#EDE9DF)
        static func lightPaperNS(glareReduction: Double) -> NSColor {
            let t = CGFloat(min(max(glareReduction, 0.0), 1.0))
            let r = 0.980 + (0.929 - 0.980) * t
            let g = 0.976 + (0.914 - 0.976) * t
            let b = 0.965 + (0.875 - 0.965) * t
            return NSColor(calibratedRed: r, green: g, blue: b, alpha: 1.0)
        }

        static func lightPaperHex(glareReduction: Double) -> String {
            let t = min(max(glareReduction, 0.0), 1.0)
            let r = Int(round((0.980 + (0.929 - 0.980) * t) * 255))
            let g = Int(round((0.976 + (0.914 - 0.976) * t) * 255))
            let b = Int(round((0.965 + (0.875 - 0.965) * t) * 255))
            return String(format: "#%02X%02X%02X", r, g, b)
        }

        static func backgroundNS(glareReduction: Double) -> NSColor {
            dynamicNSColor(
                light: lightPaperNS(glareReduction: glareReduction),
                dark: NSColor(calibratedRed: 0.078, green: 0.078, blue: 0.075, alpha: 1.0)
            )
        }

        static func floatingBarBackground(glareReduction: Double) -> Color {
            dynamicColor(
                light: lightPaperNS(glareReduction: glareReduction),
                dark: NSColor(calibratedRed: 0.118, green: 0.118, blue: 0.114, alpha: 1.0)
            )
        }

    // MARK: - Blocs, surlignages & filets

    static let codeFillNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.141, green: 0.141, blue: 0.133, alpha: 0.045),
        dark: NSColor(calibratedRed: 0.902, green: 0.894, blue: 0.871, alpha: 0.07)
    )

    static let highlightFillNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.141, green: 0.141, blue: 0.133, alpha: 0.11),
        dark: NSColor(calibratedRed: 0.902, green: 0.894, blue: 0.871, alpha: 0.16)
    )

    static let borderNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.141, green: 0.141, blue: 0.133, alpha: 0.16),
        dark: NSColor(calibratedRed: 0.902, green: 0.894, blue: 0.871, alpha: 0.20)
    )

    static var ruleNS: NSColor {
        accentNS.withAlphaComponent(0.32)
    }

    // MARK: - Tableaux

    static let tableHeaderFillNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.141, green: 0.141, blue: 0.133, alpha: 0.055),
        dark: NSColor(calibratedRed: 0.902, green: 0.894, blue: 0.871, alpha: 0.085)
    )

    static let tableAlternatingRowNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.141, green: 0.141, blue: 0.133, alpha: 0.02),
        dark: NSColor(calibratedRed: 0.902, green: 0.894, blue: 0.871, alpha: 0.03)
    )

    static let tableInnerGridNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.141, green: 0.141, blue: 0.133, alpha: 0.13),
        dark: NSColor(calibratedRed: 0.902, green: 0.894, blue: 0.871, alpha: 0.16)
    )

    // MARK: - Coloration syntaxique des blocs de code (nuances minérales sobres)

    static let codeAttributeNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.35, green: 0.32, blue: 0.28, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.78, green: 0.75, blue: 0.70, alpha: 1.0)
    )

    static let codeStringNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.45, green: 0.35, blue: 0.24, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.82, green: 0.74, blue: 0.63, alpha: 1.0)
    )

    static let codeNumberNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.26, green: 0.34, blue: 0.42, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.66, green: 0.74, blue: 0.82, alpha: 1.0)
    )

    static let codeTypeNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.30, green: 0.30, blue: 0.34, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.74, green: 0.74, blue: 0.78, alpha: 1.0)
    )

    static let codeCallNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.24, green: 0.35, blue: 0.33, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.64, green: 0.76, blue: 0.73, alpha: 1.0)
    )

    static let codePropertyNS = dynamicNSColor(
        light: NSColor(calibratedRed: 0.34, green: 0.36, blue: 0.40, alpha: 1.0),
        dark: NSColor(calibratedRed: 0.72, green: 0.74, blue: 0.78, alpha: 1.0)
    )

    // MARK: - Interfaces SwiftUI (barre flottante, réglages, inspecteurs)

    static let accent = Color(nsColor: accentNS)
    static let accentLight = Color(red: 0.141, green: 0.141, blue: 0.133)
    static let accentDark = Color(red: 0.902, green: 0.894, blue: 0.871)

    static func accent(for scheme: ColorScheme) -> Color {
        scheme == .dark ? accentDark : accentLight
    }
    
    static let floatingBarBackground = dynamicColor(
            light: NSColor(calibratedRed: 0.980, green: 0.976, blue: 0.965, alpha: 1.0),
            dark: NSColor(calibratedRed: 0.118, green: 0.118, blue: 0.114, alpha: 1.0)
        )

        // Liseré signature rouge Olivetti sur la barre flottante et le HUD
        static let floatingBarBorder = dynamicColor(
            light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.55),
            dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.60)
        )

    // MARK: - Valeurs Hexadécimales & RGBA (Aperçu WKWebView & Export HTML)

    static let backgroundHexLight = "#FAF9F6"
    static let backgroundHexDark = "#141413"

    static let textHexLight = "#1A1A19"
    static let textHexDark = "#ECEAE4"

    static let secondaryTextHexLight = "#5E5D59"
    static let secondaryTextHexDark = "#96948E"

    static let accentHexLight = "#242422"
    static let accentHexDark = "#E6E4DE"

    static let borderCSSLight = "rgba(36, 36, 34, 0.16)"
    static let borderCSSDark = "rgba(230, 228, 222, 0.20)"

    static let surfaceCSSLight = "rgba(36, 36, 34, 0.045)"
    static let surfaceCSSDark = "rgba(230, 228, 222, 0.07)"

    static let tableHeaderCSSLight = "rgba(36, 36, 34, 0.055)"
    static let tableHeaderCSSDark = "rgba(230, 228, 222, 0.085)"

    static let tableEvenRowCSSLight = "rgba(36, 36, 34, 0.02)"
    static let tableEvenRowCSSDark = "rgba(230, 228, 222, 0.03)"

    static let highlightFillCSSLight = "rgba(36, 36, 34, 0.11)"
    static let highlightFillCSSDark = "rgba(230, 228, 222, 0.16)"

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
