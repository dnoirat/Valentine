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

    // MARK: - Couleurs fondamentales Selenized (Light #FBF3DB / Dark #103C48)

    // bg_0 : #FBF3DB (251, 243, 219) en clair / #103C48 (16, 60, 72) en sombre
    static let backgroundNS = dynamicNSColor(
        light: NSColor(srgbRed: 251.0 / 255.0, green: 243.0 / 255.0, blue: 219.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 16.0 / 255.0, green: 60.0 / 255.0, blue: 72.0 / 255.0, alpha: 1.0)
    )

    // Signature Rouge Olivetti / Selenized red (#D2212D en clair / #FA5750 en sombre)
    static let olivettiRedNS = dynamicNSColor(
        light: NSColor(srgbRed: 210.0 / 255.0, green: 33.0 / 255.0, blue: 45.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 250.0 / 255.0, green: 87.0 / 255.0, blue: 80.0 / 255.0, alpha: 1.0)
    )
    static let olivettiRed = Color(nsColor: olivettiRedNS)

    // fg_0 : #53676D (83, 103, 109) en clair / #ADBCBC (173, 188, 188) en sombre
    static let textNS = dynamicNSColor(
        light: NSColor(srgbRed: 83.0 / 255.0, green: 103.0 / 255.0, blue: 109.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 173.0 / 255.0, green: 188.0 / 255.0, blue: 188.0 / 255.0, alpha: 1.0)
    )

    // Encre secondaire calibrée entre fg_0 et dim_0
    static let secondaryTextNS = dynamicNSColor(
        light: NSColor(srgbRed: 112.0 / 255.0, green: 128.0 / 255.0, blue: 130.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 142.0 / 255.0, green: 162.0 / 255.0, blue: 165.0 / 255.0, alpha: 1.0)
    )

    // dim_0 : #909995 (144, 153, 149) en clair / #72898F (114, 137, 143) en sombre
    static let syntaxNS = dynamicNSColor(
        light: NSColor(srgbRed: 144.0 / 255.0, green: 153.0 / 255.0, blue: 149.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 114.0 / 255.0, green: 137.0 / 255.0, blue: 143.0 / 255.0, alpha: 1.0)
    )

    // fg_1 : #3A4D53 (58, 77, 83) en clair / #CAD8D9 (202, 216, 217) en sombre
    static let accentNS = dynamicNSColor(
        light: NSColor(srgbRed: 58.0 / 255.0, green: 77.0 / 255.0, blue: 83.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 202.0 / 255.0, green: 216.0 / 255.0, blue: 217.0 / 255.0, alpha: 1.0)
    )

    // MARK: - Atténuation de l'éblouissement (Mode clair)

    // Selenized bg_0 (#FBF3DB) -> Parchemin chaud atténué (#EFE5C5)
    static func lightPaperNS(glareReduction: Double) -> NSColor {
        let t = CGFloat(min(max(glareReduction, 0.0), 1.0))
        let r = (251.0 + (239.0 - 251.0) * t) / 255.0
        let g = (243.0 + (229.0 - 243.0) * t) / 255.0
        let b = (219.0 + (197.0 - 219.0) * t) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }

    static func lightPaperHex(glareReduction: Double) -> String {
        let t = min(max(glareReduction, 0.0), 1.0)
        let r = Int(round(251.0 + (239.0 - 251.0) * t))
        let g = Int(round(243.0 + (229.0 - 243.0) * t))
        let b = Int(round(219.0 + (197.0 - 219.0) * t))
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    static func backgroundNS(glareReduction: Double) -> NSColor {
        dynamicNSColor(
            light: lightPaperNS(glareReduction: glareReduction),
            dark: NSColor(srgbRed: 16.0 / 255.0, green: 60.0 / 255.0, blue: 72.0 / 255.0, alpha: 1.0)
        )
    }

    static func floatingBarBackground(glareReduction: Double) -> Color {
        dynamicColor(
            light: lightPaperNS(glareReduction: glareReduction),
            dark: NSColor(srgbRed: 24.0 / 255.0, green: 73.0 / 255.0, blue: 86.0 / 255.0, alpha: 1.0)
        )
    }

    // MARK: - Blocs, surlignages & filets (bg_1 & bg_2)

    // bg_1 : #ECE3CC (236, 227, 204) / #184956 (24, 73, 86)
    static let codeFillNS = dynamicNSColor(
        light: NSColor(srgbRed: 236.0 / 255.0, green: 227.0 / 255.0, blue: 204.0 / 255.0, alpha: 0.72),
        dark: NSColor(srgbRed: 24.0 / 255.0, green: 73.0 / 255.0, blue: 86.0 / 255.0, alpha: 0.85)
    )

    static let highlightFillNS = dynamicNSColor(
        light: NSColor(srgbRed: 173.0 / 255.0, green: 137.0 / 255.0, blue: 0.0 / 255.0, alpha: 0.16),
        dark: NSColor(srgbRed: 219.0 / 255.0, green: 179.0 / 255.0, blue: 45.0 / 255.0, alpha: 0.22)
    )

    // bg_2 : #D5CDB6 (213, 205, 182) / #2D5B69 (45, 91, 105)
    static let borderNS = dynamicNSColor(
        light: NSColor(srgbRed: 213.0 / 255.0, green: 205.0 / 255.0, blue: 182.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 45.0 / 255.0, green: 91.0 / 255.0, blue: 105.0 / 255.0, alpha: 1.0)
    )

    static var ruleNS: NSColor {
        borderNS
    }

    // MARK: - Tableaux

    static let tableHeaderFillNS = dynamicNSColor(
        light: NSColor(srgbRed: 236.0 / 255.0, green: 227.0 / 255.0, blue: 204.0 / 255.0, alpha: 0.85),
        dark: NSColor(srgbRed: 24.0 / 255.0, green: 73.0 / 255.0, blue: 86.0 / 255.0, alpha: 0.90)
    )

    static let tableAlternatingRowNS = dynamicNSColor(
        light: NSColor(srgbRed: 236.0 / 255.0, green: 227.0 / 255.0, blue: 204.0 / 255.0, alpha: 0.35),
        dark: NSColor(srgbRed: 24.0 / 255.0, green: 73.0 / 255.0, blue: 86.0 / 255.0, alpha: 0.40)
    )

    static let tableInnerGridNS = dynamicNSColor(
        light: NSColor(srgbRed: 213.0 / 255.0, green: 205.0 / 255.0, blue: 182.0 / 255.0, alpha: 0.85),
        dark: NSColor(srgbRed: 45.0 / 255.0, green: 91.0 / 255.0, blue: 105.0 / 255.0, alpha: 0.85)
    )

    // MARK: - Coloration syntaxique Selenized (accents CIELAB équilibrés)

    // orange : #C25D1E / #ED8649
    static let codeAttributeNS = dynamicNSColor(
        light: NSColor(srgbRed: 194.0 / 255.0, green: 93.0 / 255.0, blue: 30.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 237.0 / 255.0, green: 134.0 / 255.0, blue: 73.0 / 255.0, alpha: 1.0)
    )

    // green : #489100 / #75B938
    static let codeStringNS = dynamicNSColor(
        light: NSColor(srgbRed: 72.0 / 255.0, green: 145.0 / 255.0, blue: 0.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 117.0 / 255.0, green: 185.0 / 255.0, blue: 56.0 / 255.0, alpha: 1.0)
    )

    // magenta : #CA4898 / #F275BE
    static let codeNumberNS = dynamicNSColor(
        light: NSColor(srgbRed: 202.0 / 255.0, green: 72.0 / 255.0, blue: 152.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 242.0 / 255.0, green: 117.0 / 255.0, blue: 190.0 / 255.0, alpha: 1.0)
    )

    // yellow : #AD8900 / #DBB32D
    static let codeTypeNS = dynamicNSColor(
        light: NSColor(srgbRed: 173.0 / 255.0, green: 137.0 / 255.0, blue: 0.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 219.0 / 255.0, green: 179.0 / 255.0, blue: 45.0 / 255.0, alpha: 1.0)
    )

    // blue : #0072D4 / #4695F7
    static let codeCallNS = dynamicNSColor(
        light: NSColor(srgbRed: 0.0 / 255.0, green: 114.0 / 255.0, blue: 212.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 70.0 / 255.0, green: 149.0 / 255.0, blue: 247.0 / 255.0, alpha: 1.0)
    )

    // cyan : #009C8F / #41C7B9
    static let codePropertyNS = dynamicNSColor(
        light: NSColor(srgbRed: 0.0 / 255.0, green: 156.0 / 255.0, blue: 143.0 / 255.0, alpha: 1.0),
        dark: NSColor(srgbRed: 65.0 / 255.0, green: 199.0 / 255.0, blue: 185.0 / 255.0, alpha: 1.0)
    )

    // MARK: - Couleurs des titres H1 à H6 (6 accents Selenized calibrés en CIELAB)

    static func headingNS(for level: Int) -> NSColor {
        switch level {
        case 1: return olivettiRedNS      // Red    : #D2212D / #FA5750
        case 2: return codeAttributeNS    // Orange : #C25D1E / #ED8649
        case 3: return codeTypeNS         // Yellow : #AD8900 / #DBB32D
        case 4: return codeStringNS       // Green  : #489100 / #75B938
        case 5: return codePropertyNS     // Cyan   : #009C8F / #41C7B9
        default: return codeCallNS        // Blue   : #0072D4 / #4695F7
        }
    }

    static func headingHex(for level: Int, isDark: Bool) -> String {
        switch (level, isDark) {
        case (1, false): return "#D2212D"
        case (1, true):  return "#FA5750"
        case (2, false): return "#C25D1E"
        case (2, true):  return "#ED8649"
        case (3, false): return "#AD8900"
        case (3, true):  return "#DBB32D"
        case (4, false): return "#489100"
        case (4, true):  return "#75B938"
        case (5, false): return "#009C8F"
        case (5, true):  return "#41C7B9"
        case (_, false): return "#0072D4"
        case (_, true):  return "#4695F7"
        }
    }

    // MARK: - Interfaces SwiftUI (barre flottante, réglages, inspecteurs)

    static let accent = Color(nsColor: accentNS)
    static let accentLight = Color(red: 58.0 / 255.0, green: 77.0 / 255.0, blue: 83.0 / 255.0)
    static let accentDark = Color(red: 202.0 / 255.0, green: 216.0 / 255.0, blue: 217.0 / 255.0)

    static func accent(for scheme: ColorScheme) -> Color {
        scheme == .dark ? accentDark : accentLight
    }

    static let floatingBarBackground = dynamicColor(
        light: NSColor(srgbRed: 236.0 / 255.0, green: 227.0 / 255.0, blue: 204.0 / 255.0, alpha: 0.96),
        dark: NSColor(srgbRed: 24.0 / 255.0, green: 73.0 / 255.0, blue: 86.0 / 255.0, alpha: 0.96)
    )

    // Liseré signature rouge Olivetti / Selenized red
    static let floatingBarBorder = dynamicColor(
        light: NSColor(srgbRed: 210.0 / 255.0, green: 33.0 / 255.0, blue: 45.0 / 255.0, alpha: 0.55),
        dark: NSColor(srgbRed: 250.0 / 255.0, green: 87.0 / 255.0, blue: 80.0 / 255.0, alpha: 0.60)
    )

    // MARK: - Valeurs Hexadécimales & RGBA (Aperçu WKWebView & Export HTML)

    static let backgroundHexLight = "#FBF3DB"
    static let backgroundHexDark = "#103C48"

    static let textHexLight = "#53676D"
    static let textHexDark = "#ADBCBC"

    static let secondaryTextHexLight = "#708082"
    static let secondaryTextHexDark = "#8EA2A5"

    static let accentHexLight = "#3A4D53"
    static let accentHexDark = "#CAD8D9"

    static let borderCSSLight = "#D5CDB6"
    static let borderCSSDark = "#2D5B69"

    static let surfaceCSSLight = "#ECE3CC"
    static let surfaceCSSDark = "#184956"

    static let tableHeaderCSSLight = "#ECE3CC"
    static let tableHeaderCSSDark = "#184956"

    static let tableEvenRowCSSLight = "rgba(236, 227, 204, 0.45)"
    static let tableEvenRowCSSDark = "rgba(24, 73, 86, 0.45)"

    static let highlightFillCSSLight = "rgba(173, 137, 0, 0.16)"
    static let highlightFillCSSDark = "rgba(219, 179, 45, 0.22)"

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
