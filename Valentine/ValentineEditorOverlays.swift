import SwiftUI
import AppKit
import Combine

struct FocusedTextViewKey: FocusedValueKey {
    typealias Value = NSTextView
}

extension FocusedValues {
    var textView: NSTextView? {
        get { self[FocusedTextViewKey.self] }
        set { self[FocusedTextViewKey.self] = newValue }
    }
}

struct ValentineSelectionFormats: Equatable {
    var isBold = false
    var isItalic = false
    var isHighlight = false
    var isStrikethrough = false
    var isInlineCode = false
    var isLink = false

    static func detect(in text: NSString, range: NSRange) -> ValentineSelectionFormats {
        guard range.length > 0, range.location >= 0, NSMaxRange(range) <= text.length else {
            return ValentineSelectionFormats()
        }

        let selected = text.substring(with: range)
        let trimmed = selected.trimmingCharacters(in: .whitespacesAndNewlines)

        func hasDelimiter(_ delimiter: String) -> Bool {
            let dLen = (delimiter as NSString).length
            if trimmed.hasPrefix(delimiter) && trimmed.hasSuffix(delimiter) && (trimmed as NSString).length > dLen * 2 {
                return true
            }
            let beforeLoc = range.location - dLen
            let afterLoc = NSMaxRange(range)
            guard beforeLoc >= 0, afterLoc + dLen <= text.length else { return false }
            let before = text.substring(with: NSRange(location: beforeLoc, length: dLen))
            let after = text.substring(with: NSRange(location: afterLoc, length: dLen))
            return before == delimiter && after == delimiter
        }

        let hasTripleStar = hasDelimiter("***") || hasDelimiter("___")
        let hasDoubleStar = hasDelimiter("**") || hasDelimiter("__")
        let hasSingleStar = (hasDelimiter("*") && !hasDoubleStar) || (hasDelimiter("_") && !hasDoubleStar)

        let isBold = hasTripleStar || hasDoubleStar
        let isItalic = hasTripleStar || hasSingleStar
        let isHighlight = hasDelimiter("==")
        let isStrikethrough = hasDelimiter("~~")
        let isInlineCode = hasDelimiter("`")

        let isLink = (trimmed.hasPrefix("[") && trimmed.contains("](") && trimmed.hasSuffix(")"))
            || (range.location > 0
                && NSMaxRange(range) + 2 < text.length
                && text.substring(with: NSRange(location: range.location - 1, length: 1)) == "["
                && text.substring(with: NSRange(location: NSMaxRange(range), length: 2)) == "](")

        return ValentineSelectionFormats(
            isBold: isBold,
            isItalic: isItalic,
            isHighlight: isHighlight,
            isStrikethrough: isStrikethrough,
            isInlineCode: isInlineCode,
            isLink: isLink
        )
    }
}

final class ValentineSelectionOverlayState: ObservableObject {
    @Published var activeFormats = ValentineSelectionFormats()
    @Published var titlebarHeight: CGFloat = 0
    @Published var titlebarGlassOpacity: Double = 0
    weak var textView: NSTextView?

    func apply(_ action: MarkdownFormattingAction) {
        let target = textView ?? (NSApp.keyWindow?.firstResponder as? NSTextView)
        guard let target else { return }
        target.window?.makeFirstResponder(target)
        MarkdownFormatter.apply(action, to: target)
    }

    func insertImage() {
        let target = (textView as? ValentineTextView)
            ?? (NSApp.keyWindow?.firstResponder as? ValentineTextView)
        guard let target else { return }
        target.window?.makeFirstResponder(target)
        target.presentImagePickerPanel()
    }
}

struct ValentineEmptyEditorView: View {
    @ObservedObject private var typography = ValentineTypographySettings.shared
    @State private var isKeyHovered = false

    private let olivettiRed = Color(red: 0.85, green: 0.18, blue: 0.16)

    private var keycapNSImage: NSImage? {
        NSImage(named: "ValentineKeyIcon")
            ?? NSImage(named: "icon_1024")
            ?? NSApp.applicationIconImage
    }

    var body: some View {
        let snapshot = typography.snapshot

        ZStack {
            Color(nsColor: snapshot.backgroundColor)
                .ignoresSafeArea()

            VStack(spacing: 22) {
                if let image = keycapNSImage {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 96, height: 96)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .scaleEffect(isKeyHovered ? 0.945 : 1.0)
                        .offset(y: isKeyHovered ? 3.5 : 0)
                        .shadow(
                            color: Color.black.opacity(isKeyHovered ? 0.16 : 0.28),
                            radius: isKeyHovered ? 4 : 14,
                            x: 0,
                            y: isKeyHovered ? 2 : 8
                        )
                        .animation(.spring(response: 0.22, dampingFraction: 0.72), value: isKeyHovered)
                        .onHover { hovering in
                            isKeyHovered = hovering
                        }
                        .accessibilityHidden(true)
                }

                VStack(spacing: 8) {
                    Text("VALENTINE")
                        .font(Font(snapshot.fontFamily.makeFont(size: 28, weight: .bold)))
                        .tracking(6)
                        .foregroundStyle(olivettiRed)
                        .accessibilityLabel("Valentine")

                    Text("L’éditeur markdown «\u{00A0}made in France\u{00A0}»")
                        .font(Font(snapshot.fontFamily.makeFont(size: 13.5, weight: .regular)))
                        .foregroundStyle(Color(nsColor: snapshot.secondaryTextColor))
                        .multilineTextAlignment(.center)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ValentineWindowChromeConfigurator(snapshot: snapshot))
    }
}
struct ValentineWindowChromeConfigurator: NSViewRepresentable {
    let snapshot: ValentineTypographySnapshot

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        applyWindowAppearance(from: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        applyWindowAppearance(from: nsView)
    }

    private func applyWindowAppearance(from view: NSView) {
        DispatchQueue.main.async { [weak view] in
            guard let window = view?.window else { return }
            if !window.styleMask.contains(.fullSizeContentView) {
                window.styleMask.insert(.fullSizeContentView)
            }
            if window.appearance?.name != snapshot.appearance?.name {
                window.appearance = snapshot.appearance
            }
            if window.backgroundColor != snapshot.backgroundColor {
                window.backgroundColor = snapshot.backgroundColor
            }
            if !window.titlebarAppearsTransparent {
                window.titlebarAppearsTransparent = true
            }
            if window.titlebarSeparatorStyle != .none {
                window.titlebarSeparatorStyle = .none
            }
            if let rootVC = window.contentViewController {
                enableFullHeightSidebars(in: rootVC)
            }
        }
    }

    private func enableFullHeightSidebars(in viewController: NSViewController) {
        if let splitVC = viewController as? NSSplitViewController {
            for item in splitVC.splitViewItems where !item.allowsFullHeightLayout {
                item.allowsFullHeightLayout = true
            }
        }
        for child in viewController.children {
            enableFullHeightSidebars(in: child)
        }
    }
}

struct ValentineTitlebarGlassOverlay: View {
    let height: CGFloat
    let opacity: Double

    var body: some View {
        GlassEffectContainer {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(.clear)
                    .glassEffect(.regular, in: .rect)

                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 0.5)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .opacity(opacity)
        .allowsHitTesting(false)
    }
}

struct ValentineBottomFormattingPalette: View {
    @ObservedObject var overlay: ValentineSelectionOverlayState

    private let olivettiRed = Color(red: 0.85, green: 0.18, blue: 0.16)

    private struct PaletteItem: Identifiable {
        let id: String
        let systemImage: String
        let help: String
        let isActive: Bool
        let action: MarkdownFormattingAction
    }

    private var inlineItems: [PaletteItem] {
        let formats = overlay.activeFormats
        return [
            PaletteItem(id: "bold", systemImage: "bold", help: "Gras (⌘B)", isActive: formats.isBold, action: .bold),
            PaletteItem(id: "italic", systemImage: "italic", help: "Italique (⌘I)", isActive: formats.isItalic, action: .italic),
            PaletteItem(id: "highlight", systemImage: "highlighter", help: "Surlignage (⌘⇧H)", isActive: formats.isHighlight, action: .highlight),
            PaletteItem(id: "strike", systemImage: "strikethrough", help: "Biffé (⌘⇧X)", isActive: formats.isStrikethrough, action: .strikethrough),
            PaletteItem(id: "code", systemImage: "chevron.left.forwardslash.chevron.right", help: "Code inline (⌘E)", isActive: formats.isInlineCode, action: .inlineCode),
            PaletteItem(id: "link", systemImage: "link", help: "Lien (⌘K)", isActive: formats.isLink, action: .link)
        ]
    }

    private var blockItems: [PaletteItem] {
        [
            PaletteItem(id: "quote", systemImage: "text.quote", help: "Citation (⌘')", isActive: false, action: .blockquote),
            PaletteItem(id: "bullet", systemImage: "list.bullet", help: "Liste à puces", isActive: false, action: .bulletList),
            PaletteItem(id: "table", systemImage: "tablecells", help: "Tableau (⌥⌘T)", isActive: false, action: .table)
        ]
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(inlineItems) { item in
                ValentinePaletteButton(
                    systemImage: item.systemImage,
                    help: item.help,
                    isActive: item.isActive,
                    accentColor: olivettiRed
                ) {
                    overlay.apply(item.action)
                }
            }

            Divider()
                .frame(height: 16)
                .opacity(0.35)
                .padding(.horizontal, 4)

            ForEach(blockItems) { item in
                ValentinePaletteButton(
                    systemImage: item.systemImage,
                    help: item.help,
                    isActive: item.isActive,
                    accentColor: olivettiRed
                ) {
                    overlay.apply(item.action)
                }
            }

            ValentinePaletteButton(
                systemImage: "photo",
                help: "Insérer une image (⇧⌘I)",
                isActive: false,
                accentColor: olivettiRed
            ) {
                overlay.insertImage()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background {
            GlassEffectContainer(spacing: 4) {
                Capsule()
                    .fill(.clear)
                    .glassEffect(.regular.interactive(), in: .capsule)
            }
            .allowsHitTesting(false)
        }
        .shadow(color: Color.black.opacity(0.10), radius: 12, x: 0, y: 4)
    }
}

private struct ValentinePaletteButton: View {
    let systemImage: String
    let help: String
    let isActive: Bool
    let accentColor: Color
    let action: () -> Void

    @State private var isHovered = false

    private var iconColor: Color {
        if isActive || isHovered {
            return accentColor
        }
        return .primary
    }

    private var badgeOpacity: Double {
        if isActive {
            return isHovered ? 0.20 : 0.14
        }
        return isHovered ? 0.09 : 0.0
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                .foregroundStyle(iconColor)
                .frame(width: 30, height: 28)
                .background {
                    Circle()
                        .fill(accentColor.opacity(badgeOpacity))
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
        .help(help)
    }
}
