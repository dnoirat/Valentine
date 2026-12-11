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

enum ValentineBackgroundPreset: String, CaseIterable, Identifiable {
    case system = "system"
    case valentine = "valentine"
    case macintosh1984 = "macintosh1984"
    case dosBlue = "dosBlue"
    case wordStar = "wordStar"
    case greenPhosphor = "greenPhosphor"
    case amberTerminal = "amberTerminal"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system:        return "Système"
        case .valentine:     return "Valentine"
        case .macintosh1984: return "Macintosh 1984"
        case .dosBlue:       return "Word 5.5"
        case .wordStar:      return "WordStar 4.0"
        case .greenPhosphor: return "Monochrome vert"
        case .amberTerminal: return "Monochrome ambre"
        }
    }

    var isRetroTerminal: Bool {
        switch self {
        case .dosBlue, .wordStar, .greenPhosphor, .amberTerminal:
            return true
        case .system, .valentine, .macintosh1984:
            return false
        }
    }

    var usesThemedAccents: Bool {
        self != .system
    }

    private static var isSystemDark: Bool {
        let match = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        return match == .darkAqua
    }

    var isDark: Bool {
        switch self {
        case .system, .valentine, .macintosh1984:
            return Self.isSystemDark
        case .dosBlue, .wordStar, .greenPhosphor, .amberTerminal:
            return true
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system, .valentine, .macintosh1984:
            return nil
        case .dosBlue, .wordStar, .greenPhosphor, .amberTerminal:
            return .dark
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system, .valentine, .macintosh1984:
            return nil
        case .dosBlue, .wordStar, .greenPhosphor, .amberTerminal:
            return NSAppearance(named: .darkAqua)
        }
    }

    func effectiveColorScheme(alwaysUseLight: Bool) -> ColorScheme? {
        if alwaysUseLight && !isRetroTerminal {
            return .light
        }
        return colorScheme
    }

    func effectiveAppearance(alwaysUseLight: Bool) -> NSAppearance? {
        if alwaysUseLight && !isRetroTerminal {
            return NSAppearance(named: .aqua)
        }
        return appearance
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
        case .valentine:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.110, green: 0.098, blue: 0.090, alpha: 1.0)
                    : NSColor(calibratedRed: 0.969, green: 0.953, blue: 0.910, alpha: 1.0)
            }
        case .macintosh1984:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 0.055, alpha: 1.0)
                    : NSColor(calibratedWhite: 1.0, alpha: 1.0)
            }
        case .dosBlue:
            return NSColor(calibratedRed: 0.0, green: 0.0, blue: 0.667, alpha: 1.0)
        case .wordStar:
            return NSColor(calibratedWhite: 0.0, alpha: 1.0)
        case .greenPhosphor:
            return NSColor(calibratedRed: 0.020, green: 0.047, blue: 0.024, alpha: 1.0)
        case .amberTerminal:
            return NSColor(calibratedRed: 0.059, green: 0.035, blue: 0.008, alpha: 1.0)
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
        case .valentine:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.929, green: 0.910, blue: 0.875, alpha: 1.0)
                    : NSColor(calibratedRed: 0.106, green: 0.102, blue: 0.094, alpha: 1.0)
            }
        case .macintosh1984:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 0.96, alpha: 1.0)
                    : NSColor(calibratedWhite: 0.0, alpha: 1.0)
            }
        case .dosBlue:
            return NSColor(calibratedWhite: 1.0, alpha: 1.0)
        case .wordStar:
            return NSColor(calibratedWhite: 0.667, alpha: 1.0)
        case .greenPhosphor:
            return NSColor(calibratedRed: 0.200, green: 1.0, blue: 0.400, alpha: 1.0)
        case .amberTerminal:
            return NSColor(calibratedRed: 1.0, green: 0.690, blue: 0.0, alpha: 1.0)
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
        case .valentine:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.635, green: 0.612, blue: 0.576, alpha: 1.0)
                    : NSColor(calibratedRed: 0.412, green: 0.396, blue: 0.373, alpha: 1.0)
            }
        case .macintosh1984:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 0.64, alpha: 1.0)
                    : NSColor(calibratedWhite: 0.35, alpha: 1.0)
            }
        case .dosBlue:
            return NSColor(calibratedWhite: 0.667, alpha: 1.0)
        case .wordStar:
            return NSColor(calibratedWhite: 0.47, alpha: 1.0)
        case .greenPhosphor:
            return NSColor(calibratedRed: 0.145, green: 0.720, blue: 0.290, alpha: 1.0)
        case .amberTerminal:
            return NSColor(calibratedRed: 0.740, green: 0.500, blue: 0.0, alpha: 1.0)
        }
    }

    var tableHeaderFillColor: NSColor {
        switch self {
        case .system:
            return NSColor.labelColor.withAlphaComponent(0.055)
        case .valentine:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.15)
                    : NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.08)
            }
        case .macintosh1984:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 1.0, alpha: 0.12)
                    : NSColor(calibratedWhite: 0.0, alpha: 0.08)
            }
        case .dosBlue:
            return NSColor(calibratedRed: 0.333, green: 1.0, blue: 1.0, alpha: 0.16)
        case .wordStar:
            return NSColor(calibratedWhite: 1.0, alpha: 0.12)
        case .greenPhosphor:
            return NSColor(calibratedRed: 0.200, green: 1.0, blue: 0.400, alpha: 0.14)
        case .amberTerminal:
            return NSColor(calibratedRed: 1.0, green: 0.690, blue: 0.0, alpha: 0.14)
        }
    }

    var tableAlternatingRowColor: NSColor {
        switch self {
        case .system:
            return NSColor.labelColor.withAlphaComponent(0.025)
        case .valentine:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.929, green: 0.910, blue: 0.875, alpha: 0.035)
                    : NSColor(calibratedRed: 0.106, green: 0.102, blue: 0.094, alpha: 0.025)
            }
        case .macintosh1984:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 1.0, alpha: 0.04)
                    : NSColor(calibratedWhite: 0.0, alpha: 0.03)
            }
        case .dosBlue:
            return NSColor(calibratedWhite: 0.0, alpha: 0.18)
        case .wordStar:
            return NSColor(calibratedWhite: 1.0, alpha: 0.04)
        case .greenPhosphor:
            return NSColor(calibratedRed: 0.200, green: 1.0, blue: 0.400, alpha: 0.05)
        case .amberTerminal:
            return NSColor(calibratedRed: 1.0, green: 0.690, blue: 0.0, alpha: 0.05)
        }
    }

    var tableInnerGridColor: NSColor {
        switch self {
        case .system:
            return NSColor.labelColor.withAlphaComponent(0.11)
        case .valentine:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.28)
                    : NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.22)
            }
        case .macintosh1984:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 1.0, alpha: 0.28)
                    : NSColor(calibratedWhite: 0.0, alpha: 0.28)
            }
        case .dosBlue:
            return NSColor(calibratedRed: 0.333, green: 1.0, blue: 1.0, alpha: 0.32)
        case .wordStar:
            return NSColor(calibratedWhite: 0.667, alpha: 0.34)
        case .greenPhosphor:
            return NSColor(calibratedRed: 0.200, green: 1.0, blue: 0.400, alpha: 0.32)
        case .amberTerminal:
            return NSColor(calibratedRed: 1.0, green: 0.690, blue: 0.0, alpha: 0.32)
        }
    }

    var floatingBarBackgroundColor: Color {
        switch self {
        case .system:
            return Color(nsColor: .windowBackgroundColor)
        case .valentine:
            return Color(nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.145, green: 0.129, blue: 0.118, alpha: 1.0)
                    : NSColor(calibratedRed: 0.969, green: 0.953, blue: 0.910, alpha: 1.0)
            })
        case .macintosh1984:
            return Color(nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 0.10, alpha: 1.0)
                    : NSColor.white
            })
        case .dosBlue:
            return Color(red: 0.0, green: 0.0, blue: 0.45)
        case .wordStar:
            return Color(white: 0.12)
        case .greenPhosphor:
            return Color(red: 0.035, green: 0.085, blue: 0.045)
        case .amberTerminal:
            return Color(red: 0.105, green: 0.065, blue: 0.015)
        }
    }

    var floatingBarBorderColor: Color {
        switch self {
        case .system:
            return Color.primary.opacity(0.14)
        case .valentine:
            return Color(nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.42)
                    : NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.35)
            })
        case .macintosh1984:
            return Color(nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor.white.withAlphaComponent(0.38)
                    : NSColor.black.withAlphaComponent(0.45)
            })
        case .dosBlue:
            return Color(red: 0.333, green: 1.0, blue: 1.0).opacity(0.65)
        case .wordStar:
            return Color(white: 0.667).opacity(0.60)
        case .greenPhosphor:
            return Color(red: 0.200, green: 1.0, blue: 0.400).opacity(0.45)
        case .amberTerminal:
            return Color(red: 1.0, green: 0.690, blue: 0.0).opacity(0.45)
        }
    }

    var syntaxColor: NSColor {
        switch self {
        case .system:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 0.72, alpha: 1.0)
                    : NSColor(calibratedWhite: 0.34, alpha: 1.0)
            }
        case .valentine:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.680, green: 0.655, blue: 0.616, alpha: 1.0)
                    : NSColor(calibratedRed: 0.361, green: 0.345, blue: 0.322, alpha: 1.0)
            }
        case .macintosh1984:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 0.62, alpha: 1.0)
                    : NSColor(calibratedWhite: 0.43, alpha: 1.0)
            }
        case .dosBlue:
            return NSColor(calibratedRed: 0.333, green: 1.0, blue: 1.0, alpha: 0.72)
        case .wordStar:
            return NSColor(calibratedWhite: 0.667, alpha: 0.55)
        case .greenPhosphor:
            return NSColor(calibratedRed: 0.118, green: 0.620, blue: 0.259, alpha: 1.0)
        case .amberTerminal:
            return NSColor(calibratedRed: 0.659, green: 0.431, blue: 0.0, alpha: 1.0)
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
        case .valentine:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.12)
                    : NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.065)
            }
        case .macintosh1984:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 1.0, alpha: 0.09)
                    : NSColor(calibratedWhite: 0.0, alpha: 0.06)
            }
        case .dosBlue:
            return NSColor(calibratedWhite: 0.0, alpha: 0.24)
        case .wordStar:
            return NSColor(calibratedWhite: 1.0, alpha: 0.08)
        case .greenPhosphor:
            return NSColor(calibratedRed: 0.200, green: 1.0, blue: 0.400, alpha: 0.09)
        case .amberTerminal:
            return NSColor(calibratedRed: 1.0, green: 0.690, blue: 0.0, alpha: 0.09)
        }
    }

    var accentColor: NSColor {
        switch self {
        case .system:
            return .controlAccentColor
        case .valentine:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 1.0)
                    : NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 1.0)
            }
        case .macintosh1984:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 1.0, alpha: 1.0)
                    : NSColor(calibratedWhite: 0.0, alpha: 1.0)
            }
        case .dosBlue:
            return NSColor(calibratedRed: 0.333, green: 1.0, blue: 1.0, alpha: 1.0)
        case .wordStar:
            return NSColor(calibratedWhite: 1.0, alpha: 1.0)
        case .greenPhosphor:
            return NSColor(calibratedRed: 0.502, green: 1.0, blue: 0.620, alpha: 1.0)
        case .amberTerminal:
            return NSColor(calibratedRed: 1.0, green: 0.824, blue: 0.302, alpha: 1.0)
        }
    }

    var accentHexString: String {
        switch self {
        case .system:
            let resolved = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? NSColor.controlAccentColor
            let r = Int(round(resolved.redComponent * 255))
            let g = Int(round(resolved.greenComponent * 255))
            let b = Int(round(resolved.blueComponent * 255))
            return String(format: "#%02X%02X%02X", r, g, b)
        case .valentine:
            return Self.isSystemDark ? "#F2443D" : "#D92E29"
        case .macintosh1984:
            return Self.isSystemDark ? "#FFFFFF" : "#000000"
        case .dosBlue:       return "#55FFFF"
        case .wordStar:      return "#FFFFFF"
        case .greenPhosphor: return "#80FF9E"
        case .amberTerminal: return "#FFD24D"
        }
    }

    var insertionPointColor: NSColor {
        switch self {
        case .dosBlue:
            return NSColor(calibratedRed: 1.0, green: 1.0, blue: 0.333, alpha: 1.0)
        default:
            return accentColor
        }
    }

    var highlightFillColor: NSColor {
        switch self {
        case .system:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.98, green: 0.85, blue: 0.18, alpha: 0.28)
                    : NSColor(calibratedRed: 1.0, green: 0.94, blue: 0.30, alpha: 0.85)
            }
        case .valentine:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.24)
                    : NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.14)
            }
        case .macintosh1984:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 1.0, alpha: 0.92)
                    : NSColor(calibratedWhite: 0.0, alpha: 0.92)
            }
        case .dosBlue:
            return NSColor(calibratedRed: 1.0, green: 1.0, blue: 0.333, alpha: 0.90)
        case .wordStar:
            return NSColor(calibratedWhite: 0.86, alpha: 0.92)
        case .greenPhosphor:
            return NSColor(calibratedRed: 0.200, green: 1.0, blue: 0.400, alpha: 0.88)
        case .amberTerminal:
            return NSColor(calibratedRed: 1.0, green: 0.690, blue: 0.0, alpha: 0.88)
        }
    }

    var highlightTextColor: NSColor {
        switch self {
        case .system:
            return textColor
        case .valentine:
            return accentColor
        case .macintosh1984:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 0.055, alpha: 1.0)
                    : NSColor(calibratedWhite: 1.0, alpha: 1.0)
            }
        case .dosBlue:
            return NSColor(calibratedWhite: 0.12, alpha: 1.0)
        case .wordStar:
            return NSColor(calibratedWhite: 0.0, alpha: 1.0)
        case .greenPhosphor:
            return NSColor(calibratedRed: 0.020, green: 0.047, blue: 0.024, alpha: 1.0)
        case .amberTerminal:
            return NSColor(calibratedRed: 0.059, green: 0.035, blue: 0.008, alpha: 1.0)
        }
    }

    var borderColor: NSColor {
        switch self {
        case .system:
            return NSColor.labelColor.withAlphaComponent(0.16)
        case .valentine:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedRed: 0.949, green: 0.267, blue: 0.239, alpha: 0.36)
                    : NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.28)
            }
        case .macintosh1984:
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor(calibratedWhite: 1.0, alpha: 0.32)
                    : NSColor(calibratedWhite: 0.0, alpha: 0.32)
            }
        case .dosBlue:
            return NSColor(calibratedWhite: 0.667, alpha: 0.45)
        case .wordStar:
            return NSColor(calibratedWhite: 0.667, alpha: 0.40)
        case .greenPhosphor:
            return NSColor(calibratedRed: 0.200, green: 1.0, blue: 0.400, alpha: 0.38)
        case .amberTerminal:
            return NSColor(calibratedRed: 1.0, green: 0.690, blue: 0.0, alpha: 0.38)
        }
    }

    var ruleColor: NSColor {
        switch self {
        case .system:
            return syntaxColor
        default:
            return accentColor.withAlphaComponent(0.85)
        }
    }

    var swatchColor: Color {
        switch self {
        case .system:
            return .white
        case .valentine:
            return Color(nsColor: backgroundColor)
        case .macintosh1984:
            return Color(nsColor: backgroundColor)
        case .dosBlue:       return Color(red: 0.0, green: 0.0, blue: 0.667)
        case .wordStar:      return .black
        case .greenPhosphor: return Color(red: 0.020, green: 0.047, blue: 0.024)
        case .amberTerminal: return Color(red: 0.059, green: 0.035, blue: 0.008)
        }
    }
}

enum ValentineFontFamily: String, CaseIterable, Identifiable {
    case courierPrime = "courierPrime"
    case plexMono = "plexMono"
    case jetBrainsMono = "jetBrainsMono"
    case sourceCodePro = "sourceCodePro"
    case menlo = "menlo"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .courierPrime:  return "Courier Prime"
        case .plexMono:      return "IBM Plex Mono"
        case .jetBrainsMono: return "JetBrains Mono"
        case .sourceCodePro: return "Source Code Pro"
        case .menlo:         return "Menlo"
        }
    }

    func makeFont(size: CGFloat, weight: NSFont.Weight = .regular, italic: Bool = false) -> NSFont {
        let isBold = weight.rawValue >= NSFont.Weight.semibold.rawValue

        switch self {
        case .courierPrime:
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
            return fallbackMonospaceFont(familyName: "Courier Prime", size: size, weight: weight, isBold: isBold, italic: italic)

        case .plexMono:
            let postScriptName: String
            switch (isBold, italic) {
            case (false, false): postScriptName = "IBMPlexMono"
            case (true, false):  postScriptName = "IBMPlexMono-Bold"
            case (false, true):  postScriptName = "IBMPlexMono-Italic"
            case (true, true):   postScriptName = "IBMPlexMono-BoldItalic"
            }
            if let customFont = NSFont(name: postScriptName, size: size) ?? NSFont(name: "IBMPlexMono-Regular", size: size) {
                return applySyntheticTraitsIfNeeded(customFont, isBold: isBold, italic: italic)
            }
            return fallbackMonospaceFont(familyName: "IBM Plex Mono", size: size, weight: weight, isBold: isBold, italic: italic)

        case .jetBrainsMono:
            let postScriptName: String
            switch (isBold, italic) {
            case (false, false): postScriptName = "JetBrainsMono-Regular"
            case (true, false):  postScriptName = "JetBrainsMono-Bold"
            case (false, true):  postScriptName = "JetBrainsMono-Italic"
            case (true, true):   postScriptName = "JetBrainsMono-BoldItalic"
            }
            if let customFont = NSFont(name: postScriptName, size: size) ?? NSFont(name: "JetBrainsMono-Regular", size: size) {
                return applySyntheticTraitsIfNeeded(customFont, isBold: isBold, italic: italic)
            }
            return fallbackMonospaceFont(familyName: "JetBrains Mono", size: size, weight: weight, isBold: isBold, italic: italic)

        case .sourceCodePro:
            let postScriptName: String
            switch (isBold, italic) {
            case (false, false): postScriptName = "SourceCodePro-Regular"
            case (true, false):  postScriptName = "SourceCodePro-Bold"
            case (false, true):  postScriptName = "SourceCodePro-It"
            case (true, true):   postScriptName = "SourceCodePro-BoldIt"
            }
            if let customFont = NSFont(name: postScriptName, size: size)
                ?? NSFont(name: isBold && italic ? "SourceCodePro-BoldItalic" : (italic ? "SourceCodePro-Italic" : "SourceCodePro-Regular"), size: size) {
                return applySyntheticTraitsIfNeeded(customFont, isBold: isBold, italic: italic)
            }
            return fallbackMonospaceFont(familyName: "Source Code Pro", size: size, weight: weight, isBold: isBold, italic: italic)

        case .menlo:
            let postScriptName: String
            switch (isBold, italic) {
            case (false, false): postScriptName = "Menlo-Regular"
            case (true, false):  postScriptName = "Menlo-Bold"
            case (false, true):  postScriptName = "Menlo-Italic"
            case (true, true):   postScriptName = "Menlo-BoldItalic"
            }
            if let menloFont = NSFont(name: postScriptName, size: size) {
                return menloFont
            }
            return fallbackMonospaceFont(familyName: "Menlo", size: size, weight: weight, isBold: isBold, italic: italic)
        }
    }

    private func applySyntheticTraitsIfNeeded(_ font: NSFont, isBold: Bool, italic: Bool) -> NSFont {
        var styled = font
        if isBold {
            styled = NSFontManager.shared.convert(styled, toHaveTrait: .boldFontMask)
        }
        if italic {
            styled = NSFontManager.shared.convert(styled, toHaveTrait: .italicFontMask)
        }
        return styled
    }

    private func fallbackMonospaceFont(
        familyName: String,
        size: CGFloat,
        weight: NSFont.Weight,
        isBold: Bool,
        italic: Bool
    ) -> NSFont {
        let font = NSFont(name: familyName, size: size) ?? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        return applySyntheticTraitsIfNeeded(font, isBold: isBold, italic: italic)
    }
}

enum ValentineHeadingFontFamily: String, CaseIterable, Identifiable {
    case sameAsBody = "sameAsBody"
    case libreBaskerville = "libreBaskerville"
    case newYork = "newYork"
    case sfPro = "sfPro"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sameAsBody:       return "Identique au texte"
        case .libreBaskerville: return "Libre Baskerville"
        case .newYork:          return "New York"
        case .sfPro:            return "SF Pro"
        }
    }

    func cssFontFamily(bodyFont: ValentineFontFamily) -> String {
        switch self {
        case .sameAsBody:
            return "'\(bodyFont.title)', monospace"
        case .libreBaskerville:
            return "'Libre Baskerville', Baskerville, Georgia, serif"
        case .newYork:
            return "ui-serif, 'New York', Baskerville, Georgia, serif"
        case .sfPro:
            return "-apple-system, BlinkMacSystemFont, 'SF Pro Display', 'SF Pro Text', sans-serif"
        }
    }

    func makeFont(
        size: CGFloat,
        weight: NSFont.Weight = .bold,
        italic: Bool = false,
        bodyFontFamily: ValentineFontFamily
    ) -> NSFont {
        switch self {
        case .sameAsBody:
            return bodyFontFamily.makeFont(size: size, weight: weight, italic: italic)

        case .libreBaskerville:
            let isBold = weight.rawValue >= NSFont.Weight.semibold.rawValue
            let postScriptName: String
            switch (isBold, italic) {
            case (false, false): postScriptName = "LibreBaskerville-Regular"
            case (true, false):  postScriptName = "LibreBaskerville-Bold"
            case (false, true):  postScriptName = "LibreBaskerville-Italic"
            case (true, true):   postScriptName = "LibreBaskerville-Bold"
            }

            if let customFont = NSFont(name: postScriptName, size: size)
                ?? NSFont(name: "LibreBaskerville-Regular", size: size) {
                if isBold && italic {
                    return NSFontManager.shared.convert(customFont, toHaveTrait: .italicFontMask)
                }
                return customFont
            }

            var fallback = NSFont(name: "Baskerville", size: size)
                ?? NSFont(name: "Georgia", size: size)
                ?? NSFont.systemFont(ofSize: size, weight: weight)
            if isBold {
                fallback = NSFontManager.shared.convert(fallback, toHaveTrait: .boldFontMask)
            }
            if italic {
                fallback = NSFontManager.shared.convert(fallback, toHaveTrait: .italicFontMask)
            }
            return fallback

        case .newYork:
            let base = NSFont.systemFont(ofSize: size, weight: weight)
            guard let serifDescriptor = base.fontDescriptor.withDesign(.serif) else {
                return base
            }
            let finalDescriptor = italic
                ? serifDescriptor.withSymbolicTraits(.italic)
                : serifDescriptor
            return NSFont(descriptor: finalDescriptor, size: size) ?? base

        case .sfPro:
            let base = NSFont.systemFont(ofSize: size, weight: weight)
            guard italic else { return base }
            let italicDescriptor = base.fontDescriptor.withSymbolicTraits(.italic)
            return NSFont(descriptor: italicDescriptor, size: size) ?? base
        }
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
    let backgroundPreset: ValentineBackgroundPreset
    let alwaysUseLightTheme: Bool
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
    var appearance: NSAppearance? { backgroundPreset.effectiveAppearance(alwaysUseLight: alwaysUseLightTheme) }
    var colorScheme: ColorScheme? { backgroundPreset.effectiveColorScheme(alwaysUseLight: alwaysUseLightTheme) }
    var tableHeaderFillColor: NSColor { backgroundPreset.tableHeaderFillColor }
    var tableAlternatingRowColor: NSColor { backgroundPreset.tableAlternatingRowColor }
    var tableInnerGridColor: NSColor { backgroundPreset.tableInnerGridColor }
    var floatingBarBackgroundColor: Color { backgroundPreset.floatingBarBackgroundColor }
    var floatingBarBorderColor: Color { backgroundPreset.floatingBarBorderColor }
    var isRetroTerminal: Bool { backgroundPreset.isRetroTerminal }
    var accentHexString: String { backgroundPreset.accentHexString }
    var usesThemedAccents: Bool {
        backgroundPreset.usesThemedAccents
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
            headingFontFamily: .sameAsBody,
            fontSize: size,
            lineSpacing: spacing,
            paragraphSpacing: pSpacing,
            firstLineIndentPoints: 0,
            maxColumnWidth: columnWidth,
            backgroundPreset: .system,
            alwaysUseLightTheme: false,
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
        static let paragraphSpacingPreset = "valentine.typography.paragraphSpacingPreset"
        static let firstLineIndentPreset = "valentine.typography.firstLineIndentPreset"
        static let columnWidthPreset = "valentine.typography.columnWidthPreset"
        static let backgroundPreset = "valentine.typography.backgroundPreset"
        static let alwaysUseLightTheme = "valentine.typography.alwaysUseLightTheme"
        static let formattingBarVisible = "valentine.typography.formattingBarVisible"
        static let typewriterScrolling = "valentine.typography.typewriterScrolling"
        static let frenchQuotes = "valentine.typography.frenchQuotes"
        static let typographicApostrophe = "valentine.typography.typographicApostrophe"
        static let smartEllipsis = "valentine.typography.smartEllipsis"
        static let smartEmDash = "valentine.typography.smartEmDash"
        static let fontFamily = "valentine.typography.fontFamily"
        static let headingFontFamily = "valentine.typography.headingFontFamily"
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

    @Published var backgroundPreset: ValentineBackgroundPreset {
        didSet {
            UserDefaults.standard.set(backgroundPreset.rawValue, forKey: Keys.backgroundPreset)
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

    @Published var fontFamily: ValentineFontFamily {
        didSet {
            UserDefaults.standard.set(fontFamily.rawValue, forKey: Keys.fontFamily)
        }
    }

    @Published var headingFontFamily: ValentineHeadingFontFamily {
        didSet {
            UserDefaults.standard.set(headingFontFamily.rawValue, forKey: Keys.headingFontFamily)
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

        if let rawFont = defaults.string(forKey: Keys.fontFamily),
           let savedFont = ValentineFontFamily(rawValue: rawFont) {
            self.fontFamily = savedFont
        } else {
            self.fontFamily = .courierPrime
        }

        if let rawHeadingFont = defaults.string(forKey: Keys.headingFontFamily),
           let savedHeadingFont = ValentineHeadingFontFamily(rawValue: rawHeadingFont) {
            self.headingFontFamily = savedHeadingFont
        } else {
            self.headingFontFamily = .sameAsBody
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

        if let rawBg = defaults.string(forKey: Keys.backgroundPreset),
           let savedBg = ValentineBackgroundPreset(rawValue: rawBg) {
            self.backgroundPreset = savedBg
        } else {
            self.backgroundPreset = .system
        }

        self.alwaysUseLightTheme = defaults.bool(forKey: Keys.alwaysUseLightTheme)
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
            backgroundPreset: backgroundPreset,
            alwaysUseLightTheme: alwaysUseLightTheme,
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
        fontFamily = .courierPrime
        headingFontFamily = .sameAsBody
        sizePreset = .m
        lineSpacingPreset = .oneHalf
        paragraphSpacingPreset = .half
        firstLineIndentPreset = .none
        columnWidthPreset = .sixtyFour
        backgroundPreset = .system
        alwaysUseLightTheme = false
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
