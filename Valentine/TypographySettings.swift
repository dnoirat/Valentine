import SwiftUI
import AppKit
import Combine

enum ValentineFontFamily: String, CaseIterable, Identifiable {
    case monospacedSystem = "Monospace système"
    case menlo = "Menlo"
    case courier = "Courier"
    case serifSystem = "Sérif système"

    var id: String { rawValue }

    func makeFont(size: CGFloat, weight: NSFont.Weight = .regular, italic: Bool = false) -> NSFont {
        let base: NSFont
        switch self {
        case .monospacedSystem:
            base = NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        case .menlo:
            base = NSFont(name: weight == .bold ? "Menlo-Bold" : "Menlo-Regular", size: size)
                ?? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        case .courier:
            base = NSFont(name: weight == .bold ? "Courier-Bold" : "Courier", size: size)
                ?? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        case .serifSystem:
            let descriptor = NSFont.systemFont(ofSize: size, weight: weight)
                .fontDescriptor.withDesign(.serif)
            base = descriptor.flatMap { NSFont(descriptor: $0, size: size) }
                ?? NSFont.systemFont(ofSize: size, weight: weight)
        }

        if italic {
            let italicDescriptor = base.fontDescriptor.withSymbolicTraits(.italic)
            return NSFont(descriptor: italicDescriptor, size: size) ?? base
        }
        return base
    }
}

struct ValentineTypographySnapshot: Equatable {
    var fontFamily: ValentineFontFamily
    var fontSize: CGFloat
    var lineSpacing: CGFloat
    var maxColumnWidth: CGFloat

    static let `default` = ValentineTypographySnapshot(
        fontFamily: .monospacedSystem,
        fontSize: 15,
        lineSpacing: 6,
        maxColumnWidth: 680
    )
}

final class ValentineTypographySettings: ObservableObject {
    static let shared = ValentineTypographySettings()

    private enum Keys {
        static let fontFamily = "valentine.typography.fontFamily"
        static let fontSize = "valentine.typography.fontSize"
        static let lineSpacing = "valentine.typography.lineSpacing"
        static let maxColumnWidth = "valentine.typography.maxColumnWidth"
    }

    @Published var fontFamily: ValentineFontFamily
    @Published var fontSize: CGFloat
    @Published var lineSpacing: CGFloat
    @Published var maxColumnWidth: CGFloat

    private var cancellables = Set<AnyCancellable>()

    var snapshot: ValentineTypographySnapshot {
        ValentineTypographySnapshot(
            fontFamily: fontFamily,
            fontSize: fontSize,
            lineSpacing: lineSpacing,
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

        $maxColumnWidth
            .dropFirst()
            .sink { defaults.set(Double($0), forKey: Keys.maxColumnWidth) }
            .store(in: &cancellables)
    }

    func resetToDefaults() {
        fontFamily = ValentineTypographySnapshot.default.fontFamily
        fontSize = ValentineTypographySnapshot.default.fontSize
        lineSpacing = ValentineTypographySnapshot.default.lineSpacing
        maxColumnWidth = ValentineTypographySnapshot.default.maxColumnWidth
    }
}
