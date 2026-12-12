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

enum ValentineParagraphSpacingPreset: String, CaseIterable, Identifiable {
    case none = "0"
    case half = "0.5"
    case single = "1"
    case oneHalf = "1.5"
    case double = "2"

    var id: String { rawValue }

    var multiplier: CGFloat {
        switch self {
        case .none:    return 0.0
        case .half:    return 0.5
        case .single:  return 1.0
        case .oneHalf: return 1.5
        case .double:  return 2.0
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

enum ValentineFontFamily: String, CaseIterable, Identifiable {
    case courierPrime = "courierPrime"

    var id: String { rawValue }

    var title: String {
        "Courier Prime"
    }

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
        let fallback = NSFont(name: "Courier Prime", size: size)
            ?? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        var styled = fallback
        if isBold {
            styled = NSFontManager.shared.convert(styled, toHaveTrait: .boldFontMask)
        }
        if italic {
            styled = NSFontManager.shared.convert(styled, toHaveTrait: .italicFontMask)
        }
        return styled
    }
}

enum ValentineHeadingFontFamily: String, CaseIterable, Identifiable {
    case newYork = "newYork"

    var id: String { rawValue }

    var title: String {
        "New York"
    }

    func cssFontFamily(bodyFont: ValentineFontFamily) -> String {
        "ui-serif, 'New York', Baskerville, Georgia, serif"
    }

    func makeFont(
        size: CGFloat,
        weight: NSFont.Weight = .bold,
        italic: Bool = false,
        bodyFontFamily: ValentineFontFamily
    ) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard let serifDescriptor = base.fontDescriptor.withDesign(.serif) else {
            return base
        }
        let finalDescriptor = italic
            ? serifDescriptor.withSymbolicTraits(.italic)
            : serifDescriptor
        return NSFont(descriptor: finalDescriptor, size: size) ?? base
    }
}

struct ValentineTypographySnapshot: Equatable {
    let fontFamily: ValentineFontFamily
    let headingFontFamily: ValentineHeadingFontFamily
    let fontSize: CGFloat
    let lineSpacing: CGFloat
    let paragraphSpacing: CGFloat
    let firstLineIndentPoints: CGFloat
    let maxColumnWidth: CGFloat
    let alwaysUseLightTheme: Bool
    let isFormattingBarVisible: Bool
    let isTypewriterScrollingEnabled: Bool
    let isTaskAutoSortEnabled: Bool
    let isFrenchQuotesEnabled: Bool
    let isTypographicApostropheEnabled: Bool
    let isSmartEllipsisEnabled: Bool
    let isSmartEmDashEnabled: Bool

    private static var isSystemDark: Bool {
        let match = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        return match == .darkAqua
    }

    private static func dynamicColor(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? dark : light
        }
    }

    var appearance: NSAppearance? {
        alwaysUseLightTheme ? NSAppearance(named: .aqua) : nil
    }

    var colorScheme: ColorScheme? {
        alwaysUseLightTheme ? .light : nil
    }

    var backgroundColor: NSColor {
        Self.dynamicColor(
            light: NSColor(calibratedRed: 0.969, green: 0.953, blue: 0.910, alpha: 1.0),
            dark: NSColor(calibratedRed: 0.110, green: 0.098, blue: 0.090, alpha: 1.0)
        )
    }

    var textColor: NSColor {
        Self.dynamicColor(
            light: NSColor(calibratedRed: 0.106, green: 0.102, blue: 0.094, alpha: 1.0),
            dark: NSColor(calibratedRed: 0.929, green: 0.910, blue: 0.875, alpha: 1.0)
        )
    }

    var secondaryTextColor: NSColor {
        Self.dynamicColor(
            light: NSColor(calibratedRed: 0.412, green: 0.396, blue: 0.373, alpha: 1.0),
            dark: NSColor(calibratedRed: 0.635, green: 0.612, blue: 0.576, alpha: 1.0)
        )
    }

    var syntaxColor: NSColor {
        Self.dynamicColor(
            light: NSColor(calibratedRed: 0.361, green: 0.345, blue: 0.322, alpha: 1.0),
            dark: NSColor(calibratedRed: 0.680, green: 0.655, blue: 0.616, alpha: 1.0)
        )
    }

    var codeFillColor: NSColor {
        Self.dynamicColor(
            light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.065),
            dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.12)
        )
    }

    var accentColor: NSColor {
        Self.dynamicColor(
            light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 1.0),
            dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 1.0)
        )
    }

    var insertionPointColor: NSColor {
        accentColor
    }

    var highlightFillColor: NSColor {
        Self.dynamicColor(
            light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.14),
            dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.24)
        )
    }

    var highlightTextColor: NSColor {
        accentColor
    }

    var borderColor: NSColor {
        Self.dynamicColor(
            light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.28),
            dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.36)
        )
    }

    var ruleColor: NSColor {
        accentColor.withAlphaComponent(0.85)
    }

    var tableHeaderFillColor: NSColor {
        Self.dynamicColor(
            light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.08),
            dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.15)
        )
    }

    var tableAlternatingRowColor: NSColor {
        Self.dynamicColor(
            light: NSColor(calibratedRed: 0.106, green: 0.102, blue: 0.094, alpha: 0.025),
            dark: NSColor(calibratedRed: 0.929, green: 0.910, blue: 0.875, alpha: 0.035)
        )
    }

    var tableInnerGridColor: NSColor {
        Self.dynamicColor(
            light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.22),
            dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.28)
        )
    }

    var floatingBarBackgroundColor: Color {
        Color(nsColor: Self.dynamicColor(
            light: NSColor(calibratedRed: 0.969, green: 0.953, blue: 0.910, alpha: 1.0),
            dark: NSColor(calibratedRed: 0.145, green: 0.129, blue: 0.118, alpha: 1.0)
        ))
    }

    var floatingBarBorderColor: Color {
        Color(nsColor: Self.dynamicColor(
            light: NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.35),
            dark: NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.42)
        ))
    }

    var accentHexString: String {
        (!alwaysUseLightTheme && Self.isSystemDark) ? "#F2443D" : "#D92E29"
    }

    func headingFont(size: CGFloat, weight: NSFont.Weight = .bold, italic: Bool = false) -> NSFont {
        headingFontFamily.makeFont(
            size: size,
            weight: weight,
            italic: italic,
            bodyFontFamily: fontFamily
        )
    }

    static let `default`: ValentineTypographySnapshot = {
        let size = ValentineFontSizePreset.m.points
        let font = ValentineFontFamily.courierPrime.makeFont(size: size)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let spacing = max(0, round(lineHeight * (ValentineLineSpacingPreset.oneHalf.multiplier - 1.0)))
        let pSpacing = round(size * ValentineParagraphSpacingPreset.half.multiplier)
        let charWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        let columnWidth = round(charWidth * CGFloat(ValentineColumnWidthPreset.sixtyFour.rawValue)) + 10
        return ValentineTypographySnapshot(
            fontFamily: .courierPrime,
            headingFontFamily: .newYork,
            fontSize: size,
            lineSpacing: spacing,
            paragraphSpacing: pSpacing,
            firstLineIndentPoints: 0,
            maxColumnWidth: columnWidth,
            alwaysUseLightTheme: false,
            isFormattingBarVisible: false,
            isTypewriterScrollingEnabled: false,
            isTaskAutoSortEnabled: false,
            isFrenchQuotesEnabled: false,
            isTypographicApostropheEnabled: false,
            isSmartEllipsisEnabled: true,
            isSmartEmDashEnabled: true
        )
    }()
}

final class ValentineTypographySettings: ObservableObject {
    static let shared = ValentineTypographySettings()

    let fontFamily: ValentineFontFamily = .courierPrime
    let headingFontFamily: ValentineHeadingFontFamily = .newYork

    private enum Keys {
        static let sizePreset = "valentine.typography.sizePreset"
        static let lineSpacingPreset = "valentine.typography.lineSpacingPreset"
        static let paragraphSpacingPreset = "valentine.typography.paragraphSpacingPreset"
        static let firstLineIndentPreset = "valentine.typography.firstLineIndentPreset"
        static let columnWidthPreset = "valentine.typography.columnWidthPreset"
        static let alwaysUseLightTheme = "valentine.typography.alwaysUseLightTheme"
        static let formattingBarVisible = "valentine.typography.formattingBarVisible"
        static let typewriterScrolling = "valentine.typography.typewriterScrolling"
        static let taskAutoSort = "valentine.typography.taskAutoSort"
        static let frenchQuotes = "valentine.typography.frenchQuotes"
        static let typographicApostrophe = "valentine.typography.typographicApostrophe"
        static let smartEllipsis = "valentine.typography.smartEllipsis"
        static let smartEmDash = "valentine.typography.smartEmDash"
        static let legacyBackgroundPreset = "valentine.typography.backgroundPreset"
    }

    @Published var paragraphSpacingPreset: ValentineParagraphSpacingPreset {
        didSet {
            UserDefaults.standard.set(paragraphSpacingPreset.rawValue, forKey: Keys.paragraphSpacingPreset)
        }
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

    @Published var alwaysUseLightTheme: Bool {
        didSet {
            UserDefaults.standard.set(alwaysUseLightTheme, forKey: Keys.alwaysUseLightTheme)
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

    @Published var isTaskAutoSortEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isTaskAutoSortEnabled, forKey: Keys.taskAutoSort)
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
        defaults.removeObject(forKey: Keys.legacyBackgroundPreset)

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

        if let rawParagraphSpacing = defaults.string(forKey: Keys.paragraphSpacingPreset),
           let savedParagraphSpacing = ValentineParagraphSpacingPreset(rawValue: rawParagraphSpacing) {
            self.paragraphSpacingPreset = savedParagraphSpacing
        } else {
            self.paragraphSpacingPreset = .half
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

        self.alwaysUseLightTheme = defaults.bool(forKey: Keys.alwaysUseLightTheme)
        self.isFormattingBarVisible = defaults.bool(forKey: Keys.formattingBarVisible)
        self.isTypewriterScrollingEnabled = defaults.bool(forKey: Keys.typewriterScrolling)
        self.isTaskAutoSortEnabled = defaults.bool(forKey: Keys.taskAutoSort)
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

    var effectiveAppearance: NSAppearance? {
        alwaysUseLightTheme ? NSAppearance(named: .aqua) : nil
    }

    var effectiveColorScheme: ColorScheme? {
        alwaysUseLightTheme ? .light : nil
    }

    var snapshot: ValentineTypographySnapshot {
        let font = fontFamily.makeFont(size: fontSize)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let spacing = max(0, round(lineHeight * (lineSpacingPreset.multiplier - 1.0)))
        let pSpacing = round(fontSize * paragraphSpacingPreset.multiplier)

        let charWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        let indentPoints = round(charWidth * CGFloat(firstLineIndentCharacters))
        let columnWidth = round(charWidth * CGFloat(columnWidthCharacters)) + 10

        return ValentineTypographySnapshot(
            fontFamily: fontFamily,
            headingFontFamily: headingFontFamily,
            fontSize: fontSize,
            lineSpacing: spacing,
            paragraphSpacing: pSpacing,
            firstLineIndentPoints: indentPoints,
            maxColumnWidth: columnWidth,
            alwaysUseLightTheme: alwaysUseLightTheme,
            isFormattingBarVisible: isFormattingBarVisible,
            isTypewriterScrollingEnabled: isTypewriterScrollingEnabled,
            isTaskAutoSortEnabled: isTaskAutoSortEnabled,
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
        paragraphSpacingPreset = .half
        firstLineIndentPreset = .none
        columnWidthPreset = .sixtyFour
        alwaysUseLightTheme = false
    }

    func resetWritingToDefaults() {
        isFormattingBarVisible = false
        isTypewriterScrollingEnabled = false
        isTaskAutoSortEnabled = false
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
