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

enum ValentineThemeMode: String, CaseIterable, Identifiable {
    case light
    case dark
    case automatic

    var id: String { rawValue }

    var label: String {
        switch self {
        case .light:     return "Clair"
        case .dark:      return "Sombre"
        case .automatic: return "Automatique"
        }
    }
}

enum ValentineFontFamily: String, CaseIterable, Identifiable {
    case ptMono = "ptMono"

    var id: String { rawValue }

    var title: String {
        "PT Mono"
    }

    private struct FontCacheKey: Hashable {
        let size: CGFloat
        let isBold: Bool
        let italic: Bool
    }

    private static var fontCache: [FontCacheKey: NSFont] = [:]

    func makeFont(size: CGFloat, weight: NSFont.Weight = .regular, italic: Bool = false) -> NSFont {
        let isBold = weight.rawValue >= NSFont.Weight.semibold.rawValue
        let key = FontCacheKey(size: size, isBold: isBold, italic: italic)
        if let cached = Self.fontCache[key] {
            return cached
        }

        let postScriptName = isBold ? "PTMono-Bold" : "PTMono-Regular"
        var resolved = NSFont(name: postScriptName, size: size)
            ?? NSFont(name: "PT Mono", size: size)
            ?? NSFont.monospacedSystemFont(ofSize: size, weight: weight)

        if isBold && !resolved.fontDescriptor.symbolicTraits.contains(.bold) {
            resolved = NSFontManager.shared.convert(resolved, toHaveTrait: .boldFontMask)
        }

        if italic {
            // Fallback oblique synthétique pour PT Mono (~14°)
            let obliqueness: CGFloat = 0.25
            let matrix = AffineTransform(
                m11: size,
                m12: 0,
                m21: obliqueness * size,
                m22: size,
                tX: 0,
                tY: 0
            )
            let descriptor = resolved.fontDescriptor.withMatrix(matrix)
            resolved = NSFont(descriptor: descriptor, size: 0) ?? resolved
        }

        Self.fontCache[key] = resolved
        return resolved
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
    let themeMode: ValentineThemeMode
    let isFormattingBarVisible: Bool
    let isTypewriterScrollingEnabled: Bool
    let isRawModeEnabled: Bool
    let isTaskAutoSortEnabled: Bool
    let isFrenchQuotesEnabled: Bool
    let isTypographicApostropheEnabled: Bool
    let isSmartEllipsisEnabled: Bool
    let isSmartEmDashEnabled: Bool
    let isHyphenationEnabled: Bool
    let isEyeComfortEnabled: Bool

    private static var isSystemDark: Bool {
        UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
    }

    var appearance: NSAppearance? {
        switch themeMode {
        case .light:     return NSAppearance(named: .aqua)
        case .dark:      return NSAppearance(named: .darkAqua)
        case .automatic: return NSAppearance(named: Self.isSystemDark ? .darkAqua : .aqua)
        }
    }

    var colorScheme: ColorScheme? {
        switch themeMode {
        case .light:     return .light
        case .dark:      return .dark
        case .automatic: return Self.isSystemDark ? .dark : .light
        }
    }

    var isDarkActive: Bool {
        switch themeMode {
        case .light:     return false
        case .dark:      return true
        case .automatic: return Self.isSystemDark
        }
    }

    var backgroundColor: NSColor { ValentinePalette.backgroundNS }
    var textColor: NSColor { ValentinePalette.textNS }
    var secondaryTextColor: NSColor { ValentinePalette.secondaryTextNS }
    var syntaxColor: NSColor { ValentinePalette.syntaxNS }
    var codeFillColor: NSColor { ValentinePalette.codeFillNS }
    var accentColor: NSColor { ValentinePalette.accentNS }
    var insertionPointColor: NSColor { ValentinePalette.olivettiRedNS }
    var highlightFillColor: NSColor { ValentinePalette.highlightFillNS }
    var highlightTextColor: NSColor { ValentinePalette.highlightTextNS }
    var borderColor: NSColor { ValentinePalette.borderNS }
    var ruleColor: NSColor { ValentinePalette.ruleNS }
    var tableHeaderFillColor: NSColor { ValentinePalette.tableHeaderFillNS }
    var tableAlternatingRowColor: NSColor { ValentinePalette.tableAlternatingRowNS }
    var tableInnerGridColor: NSColor { ValentinePalette.tableInnerGridNS }
    var floatingBarBackgroundColor: Color { ValentinePalette.floatingBarBackground }
    var floatingBarBorderColor: Color { ValentinePalette.floatingBarBorder }

    var accentHexString: String {
        ValentinePalette.accentHex(isDark: isDarkActive)
    }

    func bodyFont(size: CGFloat, weight: NSFont.Weight = .regular, italic: Bool = false) -> NSFont {
        fontFamily.makeFont(size: size, weight: weight, italic: italic)
    }

    func headingFont(size: CGFloat, weight: NSFont.Weight = .bold, italic: Bool = false) -> NSFont {
        headingFontFamily.makeFont(
            size: size,
            weight: weight,
            italic: italic,
            bodyFontFamily: fontFamily
        )
    }

    static let headingRatios: [Int: CGFloat] = [
        1: 32.0 / 18.0,
        2: 28.0 / 18.0,
        3: 24.0 / 18.0,
        4: 22.0 / 18.0,
        5: 20.0 / 18.0,
        6: 1.0
    ]

    func headingFont(forLevel level: Int) -> NSFont {
        let size = round(fontSize * (Self.headingRatios[level] ?? 1.0))
        let weight: NSFont.Weight = level >= 5 ? .regular : .bold
        return headingFont(size: size, weight: weight)
    }

    static let `default`: ValentineTypographySnapshot = {
        let size = ValentineFontSizePreset.m.points
        let font = ValentineFontFamily.ptMono.makeFont(size: size)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let spacing = max(0, round(lineHeight * (ValentineLineSpacingPreset.oneHalf.multiplier - 1.0)))
        let pSpacing = round(size * ValentineParagraphSpacingPreset.none.multiplier)
        let charWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        let columnWidth = round(charWidth * CGFloat(ValentineColumnWidthPreset.sixtyFour.rawValue)) + 10
        return ValentineTypographySnapshot(
            fontFamily: .ptMono,
            headingFontFamily: .newYork,
            fontSize: size,
            lineSpacing: spacing,
            paragraphSpacing: pSpacing,
            firstLineIndentPoints: 0,
            maxColumnWidth: columnWidth,
            themeMode: .automatic,
            isFormattingBarVisible: false,
            isTypewriterScrollingEnabled: false,
            isRawModeEnabled: false,
            isTaskAutoSortEnabled: false,
            isFrenchQuotesEnabled: false,
            isTypographicApostropheEnabled: false,
            isSmartEllipsisEnabled: true,
            isSmartEmDashEnabled: true,
            isHyphenationEnabled: false,
            isEyeComfortEnabled: false
        )
    }()
}

final class ValentineTypographySettings: ObservableObject {
    static let shared = ValentineTypographySettings()

    let fontFamily: ValentineFontFamily = .ptMono
    let headingFontFamily: ValentineHeadingFontFamily = .newYork

    private var cachedSnapshot: ValentineTypographySnapshot?
    private var themeChangeObserver: NSObjectProtocol?

    private enum Keys {
        static let sizePreset = "valentine.typography.sizePreset"
        static let lineSpacingPreset = "valentine.typography.lineSpacingPreset"
        static let paragraphSpacingPreset = "valentine.typography.paragraphSpacingPreset"
        static let firstLineIndentPreset = "valentine.typography.firstLineIndentPreset"
        static let columnWidthPreset = "valentine.typography.columnWidthPreset"
        static let themeMode = "valentine.typography.themeMode"
        static let formattingBarVisible = "valentine.typography.formattingBarVisible"
        static let typewriterScrolling = "valentine.typography.typewriterScrolling"
        static let rawMode = "valentine.typography.rawMode"
        static let taskAutoSort = "valentine.typography.taskAutoSort"
        static let frenchQuotes = "valentine.typography.frenchQuotes"
        static let typographicApostrophe = "valentine.typography.typographicApostrophe"
        static let smartEllipsis = "valentine.typography.smartEllipsis"
        static let smartEmDash = "valentine.typography.smartEmDash"
        static let hyphenation = "valentine.typography.hyphenationEnabled"
        static let eyeComfort = "valentine.typography.eyeComfort"
    }

    @Published var paragraphSpacingPreset: ValentineParagraphSpacingPreset {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(paragraphSpacingPreset.rawValue, forKey: Keys.paragraphSpacingPreset)
        }
    }

    @Published var sizePreset: ValentineFontSizePreset {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(sizePreset.rawValue, forKey: Keys.sizePreset)
        }
    }

    @Published var lineSpacingPreset: ValentineLineSpacingPreset {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(lineSpacingPreset.rawValue, forKey: Keys.lineSpacingPreset)
        }
    }

    @Published var firstLineIndentPreset: ValentineFirstLineIndentPreset {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(firstLineIndentPreset.rawValue, forKey: Keys.firstLineIndentPreset)
        }
    }

    @Published var columnWidthPreset: ValentineColumnWidthPreset {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(columnWidthPreset.rawValue, forKey: Keys.columnWidthPreset)
        }
    }

    @Published var themeMode: ValentineThemeMode {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(themeMode.rawValue, forKey: Keys.themeMode)
        }
    }

    @Published var isFormattingBarVisible: Bool {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(isFormattingBarVisible, forKey: Keys.formattingBarVisible)
        }
    }

    @Published var isTypewriterScrollingEnabled: Bool {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(isTypewriterScrollingEnabled, forKey: Keys.typewriterScrolling)
        }
    }

    @Published var isRawModeEnabled: Bool {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(isRawModeEnabled, forKey: Keys.rawMode)
        }
    }

    @Published var isTaskAutoSortEnabled: Bool {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(isTaskAutoSortEnabled, forKey: Keys.taskAutoSort)
        }
    }

    @Published var isFrenchQuotesEnabled: Bool {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(isFrenchQuotesEnabled, forKey: Keys.frenchQuotes)
        }
    }

    @Published var isTypographicApostropheEnabled: Bool {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(isTypographicApostropheEnabled, forKey: Keys.typographicApostrophe)
        }
    }

    @Published var isSmartEllipsisEnabled: Bool {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(isSmartEllipsisEnabled, forKey: Keys.smartEllipsis)
        }
    }

    @Published var isSmartEmDashEnabled: Bool {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(isSmartEmDashEnabled, forKey: Keys.smartEmDash)
        }
    }

    @Published var isHyphenationEnabled: Bool {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(isHyphenationEnabled, forKey: Keys.hyphenation)
        }
    }
    
    @Published var isEyeComfortEnabled: Bool {
        didSet {
            cachedSnapshot = nil
            UserDefaults.standard.set(isEyeComfortEnabled, forKey: Keys.eyeComfort)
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

        if let rawParagraphSpacing = defaults.string(forKey: Keys.paragraphSpacingPreset),
           let savedParagraphSpacing = ValentineParagraphSpacingPreset(rawValue: rawParagraphSpacing) {
            self.paragraphSpacingPreset = savedParagraphSpacing
        } else {
            self.paragraphSpacingPreset = .none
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

        if let rawMode = defaults.string(forKey: Keys.themeMode),
           let savedMode = ValentineThemeMode(rawValue: rawMode) {
            self.themeMode = savedMode
        } else {
            self.themeMode = .automatic
        }

        self.isFormattingBarVisible = defaults.bool(forKey: Keys.formattingBarVisible)
        self.isTypewriterScrollingEnabled = defaults.bool(forKey: Keys.typewriterScrolling)
        self.isRawModeEnabled = defaults.bool(forKey: Keys.rawMode)
        self.isTaskAutoSortEnabled = defaults.bool(forKey: Keys.taskAutoSort)
        self.isFrenchQuotesEnabled = defaults.bool(forKey: Keys.frenchQuotes)
        self.isTypographicApostropheEnabled = defaults.bool(forKey: Keys.typographicApostrophe)
        self.isSmartEllipsisEnabled = defaults.object(forKey: Keys.smartEllipsis) != nil
            ? defaults.bool(forKey: Keys.smartEllipsis)
            : true
        self.isSmartEmDashEnabled = defaults.object(forKey: Keys.smartEmDash) != nil
            ? defaults.bool(forKey: Keys.smartEmDash)
            : true
        self.isHyphenationEnabled = defaults.bool(forKey: Keys.hyphenation)
        self.isEyeComfortEnabled = defaults.bool(forKey: Keys.eyeComfort)

        themeChangeObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.themeMode == .automatic else { return }
            self.cachedSnapshot = nil
            self.objectWillChange.send()
        }
    }

    deinit {
        if let themeChangeObserver {
            DistributedNotificationCenter.default().removeObserver(themeChangeObserver)
        }
        NotificationCenter.default.addObserver(
                    forName: NSColor.systemColorsDidChangeNotification,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    guard let self else { return }
                    self.cachedSnapshot = nil
                    self.objectWillChange.send()
                }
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
        let isSystemDark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        switch themeMode {
        case .light:     return NSAppearance(named: .aqua)
        case .dark:      return NSAppearance(named: .darkAqua)
        case .automatic: return NSAppearance(named: isSystemDark ? .darkAqua : .aqua)
        }
    }

    var effectiveColorScheme: ColorScheme? {
        let isSystemDark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        switch themeMode {
        case .light:     return .light
        case .dark:      return .dark
        case .automatic: return isSystemDark ? .dark : .light
        }
    }

    var snapshot: ValentineTypographySnapshot {
        if let cachedSnapshot {
            return cachedSnapshot
        }

        let font = fontFamily.makeFont(size: fontSize)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let spacing = max(0, round(lineHeight * (lineSpacingPreset.multiplier - 1.0)))
        let pSpacing = round(fontSize * paragraphSpacingPreset.multiplier)

        let charWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        let indentPoints = round(charWidth * CGFloat(firstLineIndentCharacters))
        let columnWidth = round(charWidth * CGFloat(columnWidthCharacters)) + 10

        let built = ValentineTypographySnapshot(
            fontFamily: fontFamily,
            headingFontFamily: headingFontFamily,
            fontSize: fontSize,
            lineSpacing: spacing,
            paragraphSpacing: pSpacing,
            firstLineIndentPoints: indentPoints,
            maxColumnWidth: columnWidth,
            themeMode: themeMode,
            isFormattingBarVisible: isFormattingBarVisible,
            isTypewriterScrollingEnabled: isTypewriterScrollingEnabled,
            isRawModeEnabled: isRawModeEnabled,
            isTaskAutoSortEnabled: isTaskAutoSortEnabled,
            isFrenchQuotesEnabled: isFrenchQuotesEnabled,
            isTypographicApostropheEnabled: isTypographicApostropheEnabled,
            isSmartEllipsisEnabled: isSmartEllipsisEnabled,
            isSmartEmDashEnabled: isSmartEmDashEnabled,
            isHyphenationEnabled: isHyphenationEnabled,
            isEyeComfortEnabled: isEyeComfortEnabled,
        )
        cachedSnapshot = built
        return built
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
        paragraphSpacingPreset = .none
        firstLineIndentPreset = .none
        columnWidthPreset = .sixtyFour
        themeMode = .automatic
        isEyeComfortEnabled = false
    }

    func resetWritingToDefaults() {
        isFormattingBarVisible = false
        isTypewriterScrollingEnabled = false
        isRawModeEnabled = false
        isTaskAutoSortEnabled = false
        isFrenchQuotesEnabled = false
        isTypographicApostropheEnabled = false
        isSmartEllipsisEnabled = true
        isSmartEmDashEnabled = true
        isHyphenationEnabled = false
    }

    func resetToDefaults() {
        resetAppearanceToDefaults()
        resetWritingToDefaults()
    }
}
