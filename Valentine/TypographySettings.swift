import SwiftUI
import AppKit
import Combine

enum ValentineFontSizePreset: String, CaseIterable, Identifiable {
    case xs = "XS"
    case s = "S"
    case m = "M"
    case l = "L"
    case xl = "XL"

    var id: String { rawValue }

    var points: CGFloat {
        switch self {
        case .xs: return 14
        case .s:  return 16
        case .m:  return 18
        case .l:  return 21
        case .xl: return 24
        }
    }
}

enum ValentineLineSpacingPreset: String, CaseIterable, Identifiable {
    case single = "1"
    case oneQuarter = "1.25"
    case oneHalf = "1.5"
    case threeQuarters = "1.75"
    case double = "2"

    var id: String { rawValue }

    var multiplier: CGFloat {
        switch self {
        case .single:        return 1.0
        case .oneQuarter:    return 1.25
        case .oneHalf:       return 1.5
        case .threeQuarters: return 1.75
        case .double:        return 2.0
        }
    }
}

enum ValentineFirstLineIndentPreset: Int, CaseIterable, Identifiable {
    case none = 0
    case three = 3
    case five = 5
    case seven = 7
    case ten = 10

    var id: Int { rawValue }

    var label: String {
        "\(rawValue)"
    }
}

enum ValentineColumnWidthPreset: Int, CaseIterable, Identifiable {
    case forty = 40
    case fortyEight = 48
    case sixtyFour = 64
    case seventyTwo = 72
    case eighty = 80

    var id: Int { rawValue }

    var label: String {
        "\(rawValue)"
    }
}

enum ValentineBackgroundPreset: String, CaseIterable, Identifiable {
    case system = "system"
    case white = "white"
    case warmPaper = "warmPaper"
    case solarized = "solarized"
    case lightGray = "lightGray"
    case dosBlue = "dosBlue"
    case wordStar = "wordStar"
    case darkGray = "darkGray"
    case solarizedDark = "solarizedDark"
    case black = "black"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system:        return "Système"
        case .white:         return "Blanc"
        case .warmPaper:     return "Crème"
        case .solarized:     return "Solarisé"
        case .lightGray:     return "Gris pâle"
        case .dosBlue:       return "Word pour DOS"
        case .wordStar:      return "WordStar 4.0"
        case .darkGray:      return "Gris foncé"
        case .solarizedDark: return "Solarisé sombre"
        case .black:         return "Noir"
        }
    }

    var isRetroTerminal: Bool {
        self == .dosBlue || self == .wordStar
    }

    var isDark: Bool {
        switch self {
        case .system:
            let match = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
            return match == .darkAqua
        case .white, .warmPaper, .solarized, .lightGray:
            return false
        case .dosBlue, .wordStar, .darkGray, .solarizedDark, .black:
            return true
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system:
            return nil
        case .white, .warmPaper, .solarized, .lightGray:
            return .light
        case .dosBlue, .wordStar, .darkGray, .solarizedDark, .black:
            return .dark
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system:
            return nil
        case .white, .warmPaper, .solarized, .lightGray:
            return NSAppearance(named: .aqua)
        case .dosBlue, .wordStar, .darkGray, .solarizedDark, .black:
            return NSAppearance(named: .darkAqua)
        }
    }

    var backgroundColor: NSColor {
        switch self {
        case .system:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.118, green: 0.118, blue: 0.125, alpha: 1.0)
                    : NSColor(calibratedWhite: 1.0, alpha: 1.0)
            }
        case .white:
            return NSColor(calibratedWhite: 1.0, alpha: 1.0)
        case .warmPaper:
            // #F3F1ED
            return NSColor(calibratedRed: 0.953, green: 0.945, blue: 0.929, alpha: 1.0)
        case .solarized:
            // Solarized Light base3 (#fdf6e3)
            return NSColor(calibratedRed: 0.992, green: 0.965, blue: 0.890, alpha: 1.0)
        case .lightGray:
            return NSColor(calibratedRed: 0.902, green: 0.902, blue: 0.894, alpha: 1.0)
        case .dosBlue:
            // VGA Blue (#0000AA)
            return NSColor(calibratedRed: 0.0, green: 0.0, blue: 0.667, alpha: 1.0)
        case .wordStar:
            // Noir VGA pur (#000000)
            return NSColor(calibratedWhite: 0.0, alpha: 1.0)
        case .darkGray:
            return NSColor(calibratedRed: 0.141, green: 0.141, blue: 0.149, alpha: 1.0)
        case .solarizedDark:
            // Solarized Dark base03 (#002b36)
            return NSColor(calibratedRed: 0.000, green: 0.169, blue: 0.212, alpha: 1.0)
        case .black:
            return NSColor(calibratedRed: 0.067, green: 0.067, blue: 0.075, alpha: 1.0)
        }
    }

    var textColor: NSColor {
        switch self {
        case .system:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.910, green: 0.910, blue: 0.902, alpha: 1.0)
                    : NSColor(calibratedRed: 0.102, green: 0.102, blue: 0.110, alpha: 1.0)
            }
        case .white:
            return NSColor(calibratedRed: 0.102, green: 0.102, blue: 0.110, alpha: 1.0)
        case .warmPaper:
            return NSColor(calibratedRed: 0.122, green: 0.118, blue: 0.114, alpha: 1.0)
        case .solarized:
            return NSColor(calibratedRed: 0.180, green: 0.169, blue: 0.141, alpha: 1.0)
        case .lightGray:
            return NSColor(calibratedRed: 0.110, green: 0.110, blue: 0.118, alpha: 1.0)
        case .dosBlue:
            // VGA Bright White (#FFFFFF)
            return NSColor(calibratedWhite: 1.0, alpha: 1.0)
        case .wordStar:
            // Gris clair VGA (#AAAAAA)
            return NSColor(calibratedWhite: 0.667, alpha: 1.0)
        case .darkGray:
            return NSColor(calibratedRed: 0.898, green: 0.898, blue: 0.886, alpha: 1.0)
        case .solarizedDark:
            // Solarized Dark base0 (#839496)
            return NSColor(calibratedRed: 0.514, green: 0.580, blue: 0.588, alpha: 1.0)
        case .black:
            return NSColor(calibratedRed: 0.925, green: 0.925, blue: 0.914, alpha: 1.0)
        }
    }

    var secondaryTextColor: NSColor {
        switch self {
        case .system:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 0.60, alpha: 1.0)
                    : NSColor(calibratedWhite: 0.40, alpha: 1.0)
            }
        case .white:
            return NSColor(calibratedWhite: 0.40, alpha: 1.0)
        case .warmPaper:
            return NSColor(calibratedRed: 0.420, green: 0.408, blue: 0.392, alpha: 1.0)
        case .solarized:
            return NSColor(calibratedRed: 0.396, green: 0.369, blue: 0.322, alpha: 1.0)
        case .lightGray:
            return NSColor(calibratedRed: 0.353, green: 0.353, blue: 0.369, alpha: 1.0)
        case .dosBlue:
            // VGA Light Gray (#AAAAAA)
            return NSColor(calibratedWhite: 0.667, alpha: 1.0)
        case .wordStar:
            // Gris moyen VGA (#787878)
            return NSColor(calibratedWhite: 0.47, alpha: 1.0)
        case .darkGray:
            return NSColor(calibratedRed: 0.620, green: 0.620, blue: 0.604, alpha: 1.0)
        case .solarizedDark:
            // Solarized Dark base01 (#586e75)
            return NSColor(calibratedRed: 0.345, green: 0.431, blue: 0.459, alpha: 1.0)
        case .black:
            return NSColor(calibratedRed: 0.580, green: 0.580, blue: 0.565, alpha: 1.0)
        }
    }

    var tableHeaderFillColor: NSColor {
        switch self {
        case .dosBlue:
            return NSColor(calibratedRed: 0.333, green: 1.0, blue: 1.0, alpha: 0.16)
        case .wordStar:
            return NSColor(calibratedWhite: 1.0, alpha: 0.12)
        default:
            return NSColor.labelColor.withAlphaComponent(0.055)
        }
    }

    var tableAlternatingRowColor: NSColor {
        switch self {
        case .dosBlue:
            return NSColor(calibratedWhite: 0.0, alpha: 0.18)
        case .wordStar:
            return NSColor(calibratedWhite: 1.0, alpha: 0.04)
        default:
            return NSColor.labelColor.withAlphaComponent(0.025)
        }
    }

    var tableInnerGridColor: NSColor {
        switch self {
        case .dosBlue:
            return NSColor(calibratedRed: 0.333, green: 1.0, blue: 1.0, alpha: 0.32)
        case .wordStar:
            return NSColor(calibratedWhite: 0.667, alpha: 0.34)
        default:
            return NSColor.labelColor.withAlphaComponent(0.11)
        }
    }

    var floatingBarBackgroundColor: Color {
        switch self {
        case .dosBlue:
            // Bleu DOS soutenu façon boîte de dialogue Word 5.5
            return Color(red: 0.0, green: 0.0, blue: 0.45)
        case .wordStar:
            // Barre d'état VGA gris foncé (#1F1F1F)
            return Color(white: 0.12)
        case .solarized:
            return Color(red: 0.933, green: 0.910, blue: 0.835)
        case .solarizedDark:
            return Color(red: 0.027, green: 0.212, blue: 0.259)
        default:
            return Color(nsColor: .windowBackgroundColor)
        }
    }

    var floatingBarBorderColor: Color {
        switch self {
        case .dosBlue:
            return Color(red: 0.333, green: 1.0, blue: 1.0).opacity(0.65)
        case .wordStar:
            return Color(white: 0.667).opacity(0.60)
        default:
            return Color.primary.opacity(0.14)
        }
    }

    var syntaxColor: NSColor {
        switch self {
        case .system:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 1.0, alpha: 0.36)
                    : NSColor(calibratedWhite: 0.0, alpha: 0.36)
            }
        case .dosBlue:
            return NSColor(calibratedRed: 0.333, green: 1.0, blue: 1.0, alpha: 0.72)
        case .wordStar:
            return NSColor(calibratedWhite: 0.667, alpha: 0.55)
        case .solarizedDark:
            return NSColor(calibratedRed: 0.345, green: 0.431, blue: 0.459, alpha: 1.0)
        default:
            return isDark
                ? NSColor(calibratedWhite: 1.0, alpha: 0.36)
                : NSColor(calibratedWhite: 0.0, alpha: 0.36)
        }
    }

    var codeFillColor: NSColor {
        switch self {
        case .system:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 1.0, alpha: 0.08)
                    : NSColor(calibratedWhite: 0.0, alpha: 0.055)
            }
        case .dosBlue:
            return NSColor(calibratedWhite: 0.0, alpha: 0.24)
        case .wordStar:
            return NSColor(calibratedWhite: 1.0, alpha: 0.08)
        case .solarizedDark:
            return NSColor(calibratedRed: 0.027, green: 0.212, blue: 0.259, alpha: 1.0)
        default:
            return isDark
                ? NSColor(calibratedWhite: 1.0, alpha: 0.08)
                : NSColor(calibratedWhite: 0.0, alpha: 0.055)
        }
    }

    var accentColor: NSColor {
            switch self {
            case .dosBlue:
                // VGA Bright Cyan (#55FFFF)
                return NSColor(calibratedRed: 0.333, green: 1.0, blue: 1.0, alpha: 1.0)
            case .wordStar:
                // Blanc haute intensité VGA (#FFFFFF)
                return NSColor(calibratedWhite: 1.0, alpha: 1.0)
            default:
                // Couleur d'accentuation système macOS
                return .controlAccentColor
            }
        }

        var accentHexString: String {
            switch self {
            case .dosBlue:
                return "#55FFFF"
            case .wordStar:
                return "#FFFFFF"
            default:
                let resolved = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? NSColor.controlAccentColor
                let r = Int(round(resolved.redComponent * 255))
                let g = Int(round(resolved.greenComponent * 255))
                let b = Int(round(resolved.blueComponent * 255))
                return String(format: "#%02X%02X%02X", r, g, b)
            }
        }

    var insertionPointColor: NSColor {
        switch self {
        case .dosBlue:
            // VGA Bright Yellow (#FFFF55)
            return NSColor(calibratedRed: 1.0, green: 1.0, blue: 0.333, alpha: 1.0)
        case .wordStar:
            // Curseur blanc haute intensité VGA (#FFFFFF)
            return NSColor(calibratedWhite: 1.0, alpha: 1.0)
        default:
            return accentColor
        }
    }

    var highlightFillColor: NSColor {
        switch self {
        case .dosBlue:
            // Fond Stabilo jaune VGA (#FFFF55)
            return NSColor(calibratedRed: 1.0, green: 1.0, blue: 0.333, alpha: 0.90)
        case .wordStar:
            // Inversion vidéo VGA (bloc gris clair/blanc #DCDCDC)
            return NSColor(calibratedWhite: 0.86, alpha: 0.92)
        default:
            return accentColor.withAlphaComponent(0.16)
        }
    }

    var highlightTextColor: NSColor {
        switch self {
        case .dosBlue:
            return NSColor(calibratedWhite: 0.12, alpha: 1.0)
        case .wordStar:
            // Texte noir sur bloc inversé
            return NSColor(calibratedWhite: 0.0, alpha: 1.0)
        default:
            return accentColor
        }
    }

    var borderColor: NSColor {
        switch self {
        case .dosBlue:
            // VGA Light Gray (#AAAAAA) semi-transparent
            return NSColor(calibratedWhite: 0.667, alpha: 0.45)
        case .wordStar:
            return NSColor(calibratedWhite: 0.667, alpha: 0.40)
        default:
            return NSColor.labelColor.withAlphaComponent(0.16)
        }
    }

    var ruleColor: NSColor {
        switch self {
        case .dosBlue, .wordStar:
            return accentColor.withAlphaComponent(0.85)
        default:
            return accentColor.withAlphaComponent(0.75)
        }
    }

    var swatchColor: Color {
        switch self {
        case .system:        return .white
        case .white:         return .white
        case .warmPaper:     return Color(red: 0.953, green: 0.945, blue: 0.929)
        case .solarized:     return Color(red: 0.992, green: 0.965, blue: 0.890)
        case .lightGray:     return Color(red: 0.902, green: 0.902, blue: 0.894)
        case .dosBlue:       return Color(red: 0.0, green: 0.0, blue: 0.667)
        case .wordStar:      return .black
        case .darkGray:      return Color(red: 0.141, green: 0.141, blue: 0.149)
        case .solarizedDark: return Color(red: 0.000, green: 0.169, blue: 0.212)
        case .black:         return Color(red: 0.067, green: 0.067, blue: 0.075)
        }
    }
}

enum ValentineFontFamily {
    case courierPrime

    func makeFont(size: CGFloat, weight: NSFont.Weight = .regular, italic: Bool = false) -> NSFont {
        let isBold = weight.rawValue >= NSFont.Weight.semibold.rawValue
        let postScriptName: String

        switch (isBold, italic) {
        case (false, false): postScriptName = "CourierPrime-Regular"
        case (true, false):  postScriptName = "CourierPrime-Bold"
        case (false, true):  postScriptName = "CourierPrime-Italic"
        case (true, true):   postScriptName = "CourierPrime-BoldItalic"
        }

        if let customFont = NSFont(name: postScriptName, size: size) {
            return customFont
        }

        var font = NSFont(name: "Courier Prime", size: size) ?? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        if isBold {
            font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
        }
        if italic {
            font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
        }
        return font
    }
}

struct ValentineTypographySnapshot: Equatable {
    let fontFamily: ValentineFontFamily
    let fontSize: CGFloat
    let lineSpacing: CGFloat
    let firstLineIndentPoints: CGFloat
    let maxColumnWidth: CGFloat
    let backgroundPreset: ValentineBackgroundPreset
    let isFormattingBarVisible: Bool
    let isTypewriterScrollingEnabled: Bool
    let isFrenchQuotesEnabled: Bool
    let isTypographicApostropheEnabled: Bool
    let isSmartEllipsisEnabled: Bool
    let isSmartEmDashEnabled: Bool

    var backgroundColor: NSColor { backgroundPreset.backgroundColor }
    var textColor: NSColor { backgroundPreset.textColor }
    var secondaryTextColor: NSColor { backgroundPreset.secondaryTextColor }
    var syntaxColor: NSColor { backgroundPreset.syntaxColor }
    var codeFillColor: NSColor { backgroundPreset.codeFillColor }
    var accentColor: NSColor { backgroundPreset.accentColor }
    var insertionPointColor: NSColor { backgroundPreset.insertionPointColor }
    var highlightFillColor: NSColor { backgroundPreset.highlightFillColor }
    var highlightTextColor: NSColor { backgroundPreset.highlightTextColor }
    var borderColor: NSColor { backgroundPreset.borderColor }
    var ruleColor: NSColor { backgroundPreset.ruleColor }
    var appearance: NSAppearance? { backgroundPreset.appearance }
    var tableHeaderFillColor: NSColor { backgroundPreset.tableHeaderFillColor }
    var tableAlternatingRowColor: NSColor { backgroundPreset.tableAlternatingRowColor }
    var tableInnerGridColor: NSColor { backgroundPreset.tableInnerGridColor }
    var floatingBarBackgroundColor: Color { backgroundPreset.floatingBarBackgroundColor }
    var floatingBarBorderColor: Color { backgroundPreset.floatingBarBorderColor }
    var isRetroTerminal: Bool { backgroundPreset.isRetroTerminal }
    var accentHexString: String { backgroundPreset.accentHexString }

    static let `default`: ValentineTypographySnapshot = {
        let size = ValentineFontSizePreset.m.points
        let font = ValentineFontFamily.courierPrime.makeFont(size: size)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let spacing = max(0, round(lineHeight * (ValentineLineSpacingPreset.oneHalf.multiplier - 1.0)))
        let charWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        let columnWidth = round(charWidth * CGFloat(ValentineColumnWidthPreset.sixtyFour.rawValue)) + 10
        return ValentineTypographySnapshot(
            fontFamily: .courierPrime,
            fontSize: size,
            lineSpacing: spacing,
            firstLineIndentPoints: 0,
            maxColumnWidth: columnWidth,
            backgroundPreset: .system,
            isFormattingBarVisible: false,
            isTypewriterScrollingEnabled: false,
            isFrenchQuotesEnabled: false,
            isTypographicApostropheEnabled: false,
            isSmartEllipsisEnabled: true,
            isSmartEmDashEnabled: true
        )
    }()
}

final class ValentineTypographySettings: ObservableObject {
    static let shared = ValentineTypographySettings()

    private enum Keys {
        static let sizePreset = "valentine.typography.sizePreset"
        static let lineSpacingPreset = "valentine.typography.lineSpacingPreset"
        static let firstLineIndentPreset = "valentine.typography.firstLineIndentPreset"
        static let columnWidthPreset = "valentine.typography.columnWidthPreset"
        static let backgroundPreset = "valentine.typography.backgroundPreset"
        static let formattingBarVisible = "valentine.typography.formattingBarVisible"
        static let typewriterScrolling = "valentine.typography.typewriterScrolling"
        static let frenchQuotes = "valentine.typography.frenchQuotes"
        static let typographicApostrophe = "valentine.typography.typographicApostrophe"
        static let smartEllipsis = "valentine.typography.smartEllipsis"
        static let smartEmDash = "valentine.typography.smartEmDash"
    }

    @Published var sizePreset: ValentineFontSizePreset {
        didSet {
            UserDefaults.standard.set(sizePreset.rawValue, forKey: Keys.sizePreset)
        }
    }

    @Published var lineSpacingPreset: ValentineLineSpacingPreset {
        didSet {
            UserDefaults.standard.set(lineSpacingPreset.rawValue, forKey: Keys.lineSpacingPreset)
        }
    }

    @Published var firstLineIndentPreset: ValentineFirstLineIndentPreset {
        didSet {
            UserDefaults.standard.set(firstLineIndentPreset.rawValue, forKey: Keys.firstLineIndentPreset)
        }
    }

    @Published var columnWidthPreset: ValentineColumnWidthPreset {
        didSet {
            UserDefaults.standard.set(columnWidthPreset.rawValue, forKey: Keys.columnWidthPreset)
        }
    }

    @Published var backgroundPreset: ValentineBackgroundPreset {
        didSet {
            UserDefaults.standard.set(backgroundPreset.rawValue, forKey: Keys.backgroundPreset)
        }
    }

    @Published var isFormattingBarVisible: Bool {
        didSet {
            UserDefaults.standard.set(isFormattingBarVisible, forKey: Keys.formattingBarVisible)
        }
    }

    @Published var isTypewriterScrollingEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isTypewriterScrollingEnabled, forKey: Keys.typewriterScrolling)
        }
    }

    @Published var isFrenchQuotesEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isFrenchQuotesEnabled, forKey: Keys.frenchQuotes)
        }
    }

    @Published var isTypographicApostropheEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isTypographicApostropheEnabled, forKey: Keys.typographicApostrophe)
        }
    }

    @Published var isSmartEllipsisEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isSmartEllipsisEnabled, forKey: Keys.smartEllipsis)
        }
    }

    @Published var isSmartEmDashEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isSmartEmDashEnabled, forKey: Keys.smartEmDash)
        }
    }

    private init() {
        let defaults = UserDefaults.standard

        if let rawSize = defaults.string(forKey: Keys.sizePreset),
           let savedSize = ValentineFontSizePreset(rawValue: rawSize) {
            self.sizePreset = savedSize
        } else {
            self.sizePreset = .m
        }

        if let rawSpacing = defaults.string(forKey: Keys.lineSpacingPreset),
           let savedSpacing = ValentineLineSpacingPreset(rawValue: rawSpacing) {
            self.lineSpacingPreset = savedSpacing
        } else {
            self.lineSpacingPreset = .oneHalf
        }

        if defaults.object(forKey: Keys.firstLineIndentPreset) != nil,
           let savedIndent = ValentineFirstLineIndentPreset(rawValue: defaults.integer(forKey: Keys.firstLineIndentPreset)) {
            self.firstLineIndentPreset = savedIndent
        } else {
            self.firstLineIndentPreset = .none
        }

        if defaults.object(forKey: Keys.columnWidthPreset) != nil,
           let savedWidth = ValentineColumnWidthPreset(rawValue: defaults.integer(forKey: Keys.columnWidthPreset)) {
            self.columnWidthPreset = savedWidth
        } else {
            self.columnWidthPreset = .sixtyFour
        }

        if let rawBg = defaults.string(forKey: Keys.backgroundPreset),
           let savedBg = ValentineBackgroundPreset(rawValue: rawBg) {
            self.backgroundPreset = savedBg
        } else {
            self.backgroundPreset = .system
        }

        self.isFormattingBarVisible = defaults.bool(forKey: Keys.formattingBarVisible)
        self.isTypewriterScrollingEnabled = defaults.bool(forKey: Keys.typewriterScrolling)
        self.isFrenchQuotesEnabled = defaults.bool(forKey: Keys.frenchQuotes)
        self.isTypographicApostropheEnabled = defaults.bool(forKey: Keys.typographicApostrophe)
        self.isSmartEllipsisEnabled = defaults.object(forKey: Keys.smartEllipsis) != nil
            ? defaults.bool(forKey: Keys.smartEllipsis)
            : true
        self.isSmartEmDashEnabled = defaults.object(forKey: Keys.smartEmDash) != nil
            ? defaults.bool(forKey: Keys.smartEmDash)
            : true
    }

    var fontSize: CGFloat {
        sizePreset.points
    }

    var firstLineIndentCharacters: Int {
        firstLineIndentPreset.rawValue
    }

    var columnWidthCharacters: Int {
        columnWidthPreset.rawValue
    }

    var snapshot: ValentineTypographySnapshot {
        let font = ValentineFontFamily.courierPrime.makeFont(size: fontSize)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let spacing = max(0, round(lineHeight * (lineSpacingPreset.multiplier - 1.0)))

        let charWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        let indentPoints = round(charWidth * CGFloat(firstLineIndentCharacters))
        let columnWidth = round(charWidth * CGFloat(columnWidthCharacters)) + 10

        return ValentineTypographySnapshot(
            fontFamily: .courierPrime,
            fontSize: fontSize,
            lineSpacing: spacing,
            firstLineIndentPoints: indentPoints,
            maxColumnWidth: columnWidth,
            backgroundPreset: backgroundPreset,
            isFormattingBarVisible: isFormattingBarVisible,
            isTypewriterScrollingEnabled: isTypewriterScrollingEnabled,
            isFrenchQuotesEnabled: isFrenchQuotesEnabled,
            isTypographicApostropheEnabled: isTypographicApostropheEnabled,
            isSmartEllipsisEnabled: isSmartEllipsisEnabled,
            isSmartEmDashEnabled: isSmartEmDashEnabled
        )
    }

    func increaseFontSize() {
        let all = ValentineFontSizePreset.allCases
        guard let currentIndex = all.firstIndex(of: sizePreset),
              currentIndex + 1 < all.count else { return }
        sizePreset = all[currentIndex + 1]
    }

    func decreaseFontSize() {
        let all = ValentineFontSizePreset.allCases
        guard let currentIndex = all.firstIndex(of: sizePreset),
              currentIndex > 0 else { return }
        sizePreset = all[currentIndex - 1]
    }

    func resetFontSize() {
        sizePreset = .m
    }

    func resetAppearanceToDefaults() {
        sizePreset = .m
        lineSpacingPreset = .oneHalf
        firstLineIndentPreset = .none
        columnWidthPreset = .sixtyFour
        backgroundPreset = .system
    }

    func resetWritingToDefaults() {
        isFormattingBarVisible = false
        isTypewriterScrollingEnabled = false
        isFrenchQuotesEnabled = false
        isTypographicApostropheEnabled = false
        isSmartEllipsisEnabled = true
        isSmartEmDashEnabled = true
    }

    func resetToDefaults() {
        resetAppearanceToDefaults()
        resetWritingToDefaults()
    }
}

