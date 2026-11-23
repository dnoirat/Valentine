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

enum ValentineBackgroundPreset: String, CaseIterable, Identifiable {
    case white = "white"
    case solarized = "solarized"
    case lightGray = "lightGray"
    case darkGray = "darkGray"
    case black = "black"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .white:     return "Blanc"
        case .solarized: return "Solarisé"
        case .lightGray: return "Gris pâle"
        case .darkGray:  return "Gris foncé"
        case .black:     return "Noir"
        }
    }

    var isDark: Bool {
        switch self {
        case .white, .solarized, .lightGray:
            return false
        case .darkGray, .black:
            return true
        }
    }

    var appearance: NSAppearance? {
        NSAppearance(named: isDark ? .darkAqua : .aqua)
    }

    var backgroundColor: NSColor {
        switch self {
        case .white:
            return NSColor(calibratedWhite: 1.0, alpha: 1.0) // #FFFFFF
        case .solarized:
            return NSColor(calibratedRed: 0.992, green: 0.965, blue: 0.890, alpha: 1.0) // #FDF6E3
        case .lightGray:
            return NSColor(calibratedRed: 0.902, green: 0.902, blue: 0.894, alpha: 1.0) // #E6E6E4
        case .darkGray:
            return NSColor(calibratedRed: 0.141, green: 0.141, blue: 0.149, alpha: 1.0) // #242426
        case .black:
            return NSColor(calibratedRed: 0.067, green: 0.067, blue: 0.075, alpha: 1.0) // #111113
        }
    }

    var textColor: NSColor {
        switch self {
        case .white:
            return NSColor(calibratedRed: 0.102, green: 0.102, blue: 0.110, alpha: 1.0) // #1A1A1C
        case .solarized:
            return NSColor(calibratedRed: 0.180, green: 0.169, blue: 0.141, alpha: 1.0) // #2E2B24
        case .lightGray:
            return NSColor(calibratedRed: 0.110, green: 0.110, blue: 0.118, alpha: 1.0) // #1C1C1E
        case .darkGray:
            return NSColor(calibratedRed: 0.898, green: 0.898, blue: 0.886, alpha: 1.0) // #E5E5E2
        case .black:
            return NSColor(calibratedRed: 0.925, green: 0.925, blue: 0.914, alpha: 1.0) // #ECECE9
        }
    }

    var secondaryTextColor: NSColor {
        switch self {
        case .white:
            return NSColor(calibratedWhite: 0.40, alpha: 1.0)
        case .solarized:
            return NSColor(calibratedRed: 0.396, green: 0.369, blue: 0.322, alpha: 1.0)
        case .lightGray:
            return NSColor(calibratedRed: 0.353, green: 0.353, blue: 0.369, alpha: 1.0)
        case .darkGray:
            return NSColor(calibratedRed: 0.620, green: 0.620, blue: 0.604, alpha: 1.0)
        case .black:
            return NSColor(calibratedRed: 0.580, green: 0.580, blue: 0.565, alpha: 1.0)
        }
    }

    var syntaxColor: NSColor {
        if isDark {
            return NSColor(calibratedWhite: 1.0, alpha: 0.36)
        } else {
            return NSColor(calibratedWhite: 0.0, alpha: 0.36)
        }
    }

    var codeFillColor: NSColor {
        if isDark {
            return NSColor(calibratedWhite: 1.0, alpha: 0.08)
        } else {
            return NSColor(calibratedWhite: 0.0, alpha: 0.055)
        }
    }

    var swatchColor: Color {
        switch self {
        case .white:     return .white
        case .solarized: return Color(red: 0.992, green: 0.965, blue: 0.890)
        case .lightGray: return Color(red: 0.902, green: 0.902, blue: 0.894)
        case .darkGray:  return Color(red: 0.141, green: 0.141, blue: 0.149)
        case .black:     return Color(red: 0.067, green: 0.067, blue: 0.075)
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

    var backgroundColor: NSColor { backgroundPreset.backgroundColor }
    var textColor: NSColor { backgroundPreset.textColor }
    var secondaryTextColor: NSColor { backgroundPreset.secondaryTextColor }
    var syntaxColor: NSColor { backgroundPreset.syntaxColor }
    var codeFillColor: NSColor { backgroundPreset.codeFillColor }
    var appearance: NSAppearance? { backgroundPreset.appearance }

    static let `default`: ValentineTypographySnapshot = {
        let size = ValentineFontSizePreset.m.points
        let font = ValentineFontFamily.courierPrime.makeFont(size: size)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let spacing = max(0, round(lineHeight * (ValentineLineSpacingPreset.oneHalf.multiplier - 1.0)))
        return ValentineTypographySnapshot(
            fontFamily: .courierPrime,
            fontSize: size,
            lineSpacing: spacing,
            firstLineIndentPoints: 0,
            maxColumnWidth: 680,
            backgroundPreset: .white
        )
    }()
}

final class ValentineTypographySettings: ObservableObject {
    static let shared = ValentineTypographySettings()

    private enum Keys {
        static let sizePreset = "valentine.typography.sizePreset"
        static let lineSpacingPreset = "valentine.typography.lineSpacingPreset"
        static let firstLineIndentPreset = "valentine.typography.firstLineIndentPreset"
        static let backgroundPreset = "valentine.typography.backgroundPreset"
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

    @Published var backgroundPreset: ValentineBackgroundPreset {
        didSet {
            UserDefaults.standard.set(backgroundPreset.rawValue, forKey: Keys.backgroundPreset)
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

        if let rawBg = defaults.string(forKey: Keys.backgroundPreset),
           let savedBg = ValentineBackgroundPreset(rawValue: rawBg) {
            self.backgroundPreset = savedBg
        } else {
            self.backgroundPreset = .white
        }
    }

    var fontSize: CGFloat {
        sizePreset.points
    }

    var firstLineIndentCharacters: Int {
        firstLineIndentPreset.rawValue
    }

    var snapshot: ValentineTypographySnapshot {
        let font = ValentineFontFamily.courierPrime.makeFont(size: fontSize)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let spacing = max(0, round(lineHeight * (lineSpacingPreset.multiplier - 1.0)))

        let charWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        let indentPoints = round(charWidth * CGFloat(firstLineIndentCharacters))

        let columnWidth: CGFloat
        switch sizePreset {
        case .xs: columnWidth = 600
        case .s:  columnWidth = 640
        case .m:  columnWidth = 680
        case .l:  columnWidth = 740
        case .xl: columnWidth = 800
        }

        return ValentineTypographySnapshot(
            fontFamily: .courierPrime,
            fontSize: fontSize,
            lineSpacing: spacing,
            firstLineIndentPoints: indentPoints,
            maxColumnWidth: columnWidth,
            backgroundPreset: backgroundPreset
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

    func resetToDefaults() {
        sizePreset = .m
        lineSpacingPreset = .oneHalf
        firstLineIndentPreset = .none
        backgroundPreset = .white
    }
}
