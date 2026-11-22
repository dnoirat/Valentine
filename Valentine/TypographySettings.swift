import SwiftUI 
import AppKit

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
