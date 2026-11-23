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

    var pointSize: CGFloat {
        switch self {
        case .xs: return 14
        case .s:  return 16
        case .m:  return 18
        case .l:  return 21
        case .xl: return 24
        }
    }

    static func closest(to size: CGFloat) -> ValentineFontSizePreset {
        allCases.min(by: { abs($0.pointSize - size) < abs($1.pointSize - size) }) ?? .m
    }
}

enum ValentineLineSpacingPreset: String, CaseIterable, Identifiable {
    case one = "1"
    case oneAndQuarter = "1.25"
    case oneAndHalf = "1.5"
    case oneAndThreeQuarters = "1.75"
    case two = "2"

    var id: String { rawValue }

    var spacingPoints: CGFloat {
        switch self {
        case .one:                 return 0
        case .oneAndQuarter:       return 3
        case .oneAndHalf:          return 6
        case .oneAndThreeQuarters: return 10
        case .two:                 return 14
        }
    }

    static func closest(to spacing: CGFloat) -> ValentineLineSpacingPreset {
        allCases.min(by: { abs($0.spacingPoints - spacing) < abs($1.spacingPoints - spacing) }) ?? .oneAndHalf
    }
}

enum ValentineFirstLineIndentPreset: Int, CaseIterable, Identifiable {
    case zero = 0
    case three = 3
    case five = 5
    case seven = 7
    case ten = 10

    var id: Int { rawValue }

    var label: String { "\(rawValue)" }

    var characterCount: Int { rawValue }

    static func closest(to count: Int) -> ValentineFirstLineIndentPreset {
        allCases.min(by: { abs($0.characterCount - count) < abs($1.characterCount - count) }) ?? .zero
    }
}

enum ValentineFontFamily: String, CaseIterable, Identifiable {
    case courierPrime = "Courier Prime"

    var id: String { rawValue }

    func makeFont(size: CGFloat, weight: NSFont.Weight = .regular, italic: Bool = false) -> NSFont {
        let isBold = weight.rawValue >= NSFont.Weight.semibold.rawValue

        let postScriptName: String
        switch (isBold, italic) {
        case (false, false): postScriptName = "CourierPrime-Regular"
        case (false, true):  postScriptName = "CourierPrime-Italic"
        case (true, false):  postScriptName = "CourierPrime-Bold"
        case (true, true):   postScriptName = "CourierPrime-BoldItalic"
        }

        if let exactFont = NSFont(name: postScriptName, size: size) {
            return exactFont
        }

        var traits: NSFontTraitMask = []
        if isBold { traits.insert(.boldFontMask) }
        if italic { traits.insert(.italicFontMask) }

        if let familyFont = NSFontManager.shared.font(
            withFamily: rawValue,
            traits: traits,
            weight: isBold ? 9 : 5,
            size: size
        ) {
            return familyFont
        }

        let fallback = NSFont.monospacedSystemFont(ofSize: size, weight: isBold ? .bold : .regular)
        if italic {
            let italicDescriptor = fallback.fontDescriptor.withSymbolicTraits(.italic)
            return NSFont(descriptor: italicDescriptor, size: size) ?? fallback
        }
        return fallback
    }
}

struct ValentineTypographySnapshot: Equatable {
    var fontFamily: ValentineFontFamily
    var fontSize: CGFloat
    var lineSpacing: CGFloat
    var firstLineIndentCharacters: Int
    var maxColumnWidth: CGFloat

    var firstLineIndentPoints: CGFloat {
        guard firstLineIndentCharacters > 0 else { return 0 }
        let font = fontFamily.makeFont(size: fontSize)
        let charWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        return ceil(charWidth * CGFloat(firstLineIndentCharacters))
    }

    static let `default` = ValentineTypographySnapshot(
        fontFamily: .courierPrime,
        fontSize: ValentineFontSizePreset.m.pointSize,
        lineSpacing: ValentineLineSpacingPreset.oneAndHalf.spacingPoints,
        firstLineIndentCharacters: ValentineFirstLineIndentPreset.zero.characterCount,
        maxColumnWidth: 680
    )
}

final class ValentineTypographySettings: ObservableObject {
    static let shared = ValentineTypographySettings()

    private enum Keys {
        static let fontFamily = "valentine.typography.fontFamily"
        static let fontSize = "valentine.typography.fontSize"
        static let lineSpacing = "valentine.typography.lineSpacing"
        static let firstLineIndent = "valentine.typography.firstLineIndent"
        static let maxColumnWidth = "valentine.typography.maxColumnWidth"
    }

    @Published var fontFamily: ValentineFontFamily
    @Published var fontSize: CGFloat
    @Published var lineSpacing: CGFloat
    @Published var firstLineIndentCharacters: Int
    @Published var maxColumnWidth: CGFloat

    private var cancellables = Set<AnyCancellable>()

    var sizePreset: ValentineFontSizePreset {
        get { ValentineFontSizePreset.closest(to: fontSize) }
        set { fontSize = newValue.pointSize }
    }

    var lineSpacingPreset: ValentineLineSpacingPreset {
        get { ValentineLineSpacingPreset.closest(to: lineSpacing) }
        set { lineSpacing = newValue.spacingPoints }
    }

    var firstLineIndentPreset: ValentineFirstLineIndentPreset {
        get { ValentineFirstLineIndentPreset.closest(to: firstLineIndentCharacters) }
        set { firstLineIndentCharacters = newValue.characterCount }
    }

    var snapshot: ValentineTypographySnapshot {
        ValentineTypographySnapshot(
            fontFamily: fontFamily,
            fontSize: fontSize,
            lineSpacing: lineSpacing,
            firstLineIndentCharacters: firstLineIndentCharacters,
            maxColumnWidth: maxColumnWidth
        )
    }

    init() {
        let defaults = UserDefaults.standard

        if let rawFamily = defaults.string(forKey: Keys.fontFamily),
           let family = ValentineFontFamily(rawValue: rawFamily) {
            self.fontFamily = family
        } else {
            self.fontFamily = ValentineTypographySnapshot.default.fontFamily
        }

        let storedSize = defaults.double(forKey: Keys.fontSize)
        self.fontSize = storedSize > 0 ? CGFloat(storedSize) : ValentineTypographySnapshot.default.fontSize

        let storedSpacing = defaults.object(forKey: Keys.lineSpacing) as? Double
        self.lineSpacing = storedSpacing != nil ? CGFloat(storedSpacing!) : ValentineTypographySnapshot.default.lineSpacing

        let storedIndent = defaults.object(forKey: Keys.firstLineIndent) as? Int
        self.firstLineIndentCharacters = storedIndent ?? ValentineTypographySnapshot.default.firstLineIndentCharacters

        let storedWidth = defaults.double(forKey: Keys.maxColumnWidth)
        self.maxColumnWidth = storedWidth > 0 ? CGFloat(storedWidth) : ValentineTypographySnapshot.default.maxColumnWidth

        $fontFamily
            .dropFirst()
            .sink { defaults.set($0.rawValue, forKey: Keys.fontFamily) }
            .store(in: &cancellables)

        $fontSize
            .dropFirst()
            .sink { defaults.set(Double($0), forKey: Keys.fontSize) }
            .store(in: &cancellables)

        $lineSpacing
            .dropFirst()
            .sink { defaults.set(Double($0), forKey: Keys.lineSpacing) }
            .store(in: &cancellables)

        $firstLineIndentCharacters
            .dropFirst()
            .sink { defaults.set($0, forKey: Keys.firstLineIndent) }
            .store(in: &cancellables)

        $maxColumnWidth
            .dropFirst()
            .sink { defaults.set(Double($0), forKey: Keys.maxColumnWidth) }
            .store(in: &cancellables)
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
        fontFamily = ValentineTypographySnapshot.default.fontFamily
        fontSize = ValentineTypographySnapshot.default.fontSize
        lineSpacing = ValentineTypographySnapshot.default.lineSpacing
        firstLineIndentCharacters = ValentineTypographySnapshot.default.firstLineIndentCharacters
        maxColumnWidth = ValentineTypographySnapshot.default.maxColumnWidth
    }
}
