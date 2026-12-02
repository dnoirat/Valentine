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
    var isUnderline = false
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
        let hasDoubleTilde = hasDelimiter("~~")
        let isUnderline = hasDelimiter("~") && !hasDoubleTilde
        let isStrikethrough = hasDoubleTilde
        let isInlineCode = hasDelimiter("`")

        let isLink = (trimmed.hasPrefix("[") && trimmed.contains("](") && trimmed.hasSuffix(")"))
            || (range.location > 0
                && NSMaxRange(range) + 2 < text.length
                && text.substring(with: NSRange(location: range.location - 1, length: 1)) == "["
                && text.substring(with: NSRange(location: NSMaxRange(range), length: 2)) == "](")

        return ValentineSelectionFormats(
            isBold: isBold,
            isItalic: isItalic,
            isUnderline: isUnderline,
            isHighlight: isHighlight,
            isStrikethrough: isStrikethrough,
            isInlineCode: isInlineCode,
            isLink: isLink
        )
    }
}

final class ValentineSelectionOverlayState: ObservableObject {
    @Published var activeFormats = ValentineSelectionFormats()
    @Published var isInsideTable: Bool = false
    @Published var titlebarHeight: CGFloat = 0
    @Published var titlebarGlassOpacity: Double = 0
    @Published var scrollProgress: Double = 0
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

    private var systemAccent: Color {
        Color(nsColor: .controlAccentColor)
    }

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
                        .font(Font(snapshot.fontFamily.makeFont(size: 15, weight: .regular)))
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

struct ValentineWindowResolver: NSViewRepresentable {
    let onResolve: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        resolveWindow(from: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        resolveWindow(from: nsView)
    }

    private func resolveWindow(from view: NSView) {
        DispatchQueue.main.async { [weak view] in
            if let window = view?.window {
                onResolve(window)
            }
        }
    }
}

struct ValentineFocusModeExitButton: View {
    let action: () -> Void

    @ObservedObject private var typography = ValentineTypographySettings.shared
    @State private var isHovered = false

    private var activeAccent: Color {
        Color(nsColor: typography.snapshot.accentColor)
    }

    private var isDosBlue: Bool {
        typography.backgroundPreset == .dosBlue
    }
    
    private var isRetroTheme: Bool {
        typography.backgroundPreset.isRetroTerminal
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isHovered ? activeAccent : .primary)
                .frame(width: 34, height: 34)
                .background {
                    if isDosBlue {
                        Circle()
                            .fill(typography.snapshot.floatingBarBackgroundColor)
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        isHovered ? activeAccent : typography.snapshot.floatingBarBorderColor,
                                        lineWidth: 1
                                    )
                            )
                    } else {
                        GlassEffectContainer(spacing: 4) {
                            Circle()
                                .fill(.clear)
                                .glassEffect(.regular.interactive(), in: .circle)
                        }
                        .allowsHitTesting(false)
                    }
                }
                .shadow(color: Color.black.opacity(isDosBlue ? 0.35 : 0.12), radius: 10, x: 0, y: 4)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
        .accessibilityLabel("Quitter le mode concentration")
        .help("Quitter le mode concentration (⇧⌘F)")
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
    @ObservedObject private var typography = ValentineTypographySettings.shared

    private var activeAccent: Color {
        Color(nsColor: typography.snapshot.accentColor)
    }

    private var isDosBlue: Bool {
        typography.backgroundPreset == .dosBlue
    }
    
    private var isRetroTheme: Bool {
        typography.backgroundPreset.isRetroTerminal
    }

    private struct PaletteItem: Identifiable {
        let id: String
        let systemImage: String
        let help: String
        let isActive: Bool
        let isDisabled: Bool
        let action: MarkdownFormattingAction
    }

    private var inlineItems: [PaletteItem] {
        let formats = overlay.activeFormats
        return [
            PaletteItem(id: "bold", systemImage: "bold", help: "Gras (⌘B)", isActive: formats.isBold, isDisabled: false, action: .bold),
            PaletteItem(id: "italic", systemImage: "italic", help: "Italique (⌘I)", isActive: formats.isItalic, isDisabled: false, action: .italic),
            PaletteItem(id: "underline", systemImage: "underline", help: "Souligné (⌘U)", isActive: formats.isUnderline, isDisabled: false, action: .underline),
            PaletteItem(id: "highlight", systemImage: "highlighter", help: "Surlignage (⌘⇧H)", isActive: formats.isHighlight, isDisabled: false, action: .highlight),
            PaletteItem(id: "strike", systemImage: "strikethrough", help: "Biffé (⌘⇧X)", isActive: formats.isStrikethrough, isDisabled: false, action: .strikethrough),
            PaletteItem(id: "code", systemImage: "chevron.left.forwardslash.chevron.right", help: "Code inline (⌘E)", isActive: formats.isInlineCode, isDisabled: false, action: .inlineCode),
            PaletteItem(id: "link", systemImage: "link", help: "Lien (⌘K)", isActive: formats.isLink, isDisabled: false, action: .link)
        ]
    }

    private var blockItems: [PaletteItem] {
            [
                PaletteItem(id: "quote", systemImage: "text.quote", help: "Citation (⌘')", isActive: false, isDisabled: false, action: .blockquote),
                PaletteItem(id: "bullet", systemImage: "list.bullet", help: "Liste à puces", isActive: false, isDisabled: false, action: .bulletList),
                PaletteItem(id: "numbered", systemImage: "list.number", help: "Liste numérotée", isActive: false, isDisabled: false, action: .numberedList),
                PaletteItem(id: "task", systemImage: "checkmark.square", help: "Liste de tâches (⇧⌘L)", isActive: false, isDisabled: false, action: .taskList),
                PaletteItem(id: "table", systemImage: "tablecells", help: "Tableau (⌥⌘T)", isActive: false, isDisabled: overlay.isInsideTable, action: .table)
            ]
        }

    var body: some View {
        let accent = activeAccent

        HStack(spacing: 2) {
            ForEach(inlineItems) { item in
                ValentinePaletteButton(
                    systemImage: item.systemImage,
                    help: item.help,
                    isActive: item.isActive,
                    isDisabled: item.isDisabled,
                    accentColor: accent
                ) {
                    overlay.apply(item.action)
                }
            }

            Divider()
                .frame(height: 16)
                .opacity(isDosBlue ? 0.55 : 0.35)
                .padding(.horizontal, 4)

            ValentineHeadingHoverButton(accentColor: accent, isDosBlue: isDosBlue) { level in
                overlay.apply(.heading(level: level))
            }

            ForEach(blockItems) { item in
                ValentinePaletteButton(
                    systemImage: item.systemImage,
                    help: item.help,
                    isActive: item.isActive,
                    isDisabled: item.isDisabled,
                    accentColor: accent
                ) {
                    overlay.apply(item.action)
                }
            }

            ValentinePaletteButton(
                systemImage: "photo",
                help: "Insérer une image (⇧⌘I)",
                isActive: false,
                isDisabled: false,
                accentColor: accent
            ) {
                overlay.insertImage()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background {
            if isDosBlue {
                Capsule()
                    .fill(typography.snapshot.floatingBarBackgroundColor)
                    .overlay(
                        Capsule()
                            .strokeBorder(typography.snapshot.floatingBarBorderColor, lineWidth: 1)
                    )
            } else {
                GlassEffectContainer(spacing: 4) {
                    Capsule()
                        .fill(.clear)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                .allowsHitTesting(false)
            }
        }
        .shadow(color: Color.black.opacity(isDosBlue ? 0.35 : 0.10), radius: 12, x: 0, y: 4)
    }
}

private struct ValentineHeadingHoverButton: View {
    let accentColor: Color
    let isDosBlue: Bool
    let onSelectLevel: (Int) -> Void

    @State private var isHoveringButton = false
    @State private var isHoveringMenu = false
    @State private var closeTask: Task<Void, Never>?

    private var isMenuVisible: Bool {
        isHoveringButton || isHoveringMenu
    }

    private func scheduleCloseCheck() {
        closeTask?.cancel()
        closeTask = Task {
            try? await Task.sleep(nanoseconds: 140_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.14)) {
                    isHoveringButton = false
                    isHoveringMenu = false
                }
            }
        }
    }

    private func closeImmediately() {
        closeTask?.cancel()
        isHoveringButton = false
        isHoveringMenu = false
    }

    var body: some View {
        Button {
            closeImmediately()
            onSelectLevel(1)
        } label: {
            Image(systemName: "textformat.size")
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(isMenuVisible ? accentColor : .primary)
                .frame(width: 30, height: 28)
                .background {
                    Circle()
                        .fill(accentColor.opacity(isMenuVisible ? 0.16 : 0.0))
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Titre (survoler pour choisir le niveau)")
        .onHover { hovering in
            if hovering {
                closeTask?.cancel()
                withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                    isHoveringButton = true
                }
            } else {
                isHoveringButton = false
                if !isHoveringMenu {
                    scheduleCloseCheck()
                }
            }
        }
        .overlay(alignment: .bottom) {
            if isMenuVisible {
                VStack(spacing: 0) {
                    HStack(spacing: 2) {
                        ForEach(1...6, id: \.self) { level in
                            ValentineHeadingLevelPill(
                                level: level,
                                accentColor: accentColor
                            ) {
                                closeImmediately()
                                onSelectLevel(level)
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background {
                        if isDosBlue {
                            Capsule()
                                .fill(ValentineTypographySettings.shared.snapshot.floatingBarBackgroundColor)
                                .overlay(
                                    Capsule()
                                        .strokeBorder(ValentineTypographySettings.shared.snapshot.floatingBarBorderColor, lineWidth: 1)
                                )
                        } else {
                            GlassEffectContainer(spacing: 2) {
                                Capsule()
                                    .fill(.clear)
                                    .glassEffect(.regular.interactive(), in: .capsule)
                            }
                            .allowsHitTesting(false)
                        }
                    }
                    .shadow(color: Color.black.opacity(isDosBlue ? 0.35 : 0.12), radius: 10, x: 0, y: 4)

                    // Pont transparent de 8 pt reliant la capsule au bouton pour éviter toute perte de survol
                    Color.clear
                        .frame(height: 8)
                }
                .contentShape(Rectangle())
                .fixedSize()
                .offset(y: -28)
                .onHover { hovering in
                    if hovering {
                        closeTask?.cancel()
                        isHoveringMenu = true
                    } else {
                        isHoveringMenu = false
                        if !isHoveringButton {
                            scheduleCloseCheck()
                        }
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            closeImmediately()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSTextView.didChangeSelectionNotification)) { _ in
            if isMenuVisible {
                closeImmediately()
            }
        }
    }
}

private struct ValentineHeadingLevelPill: View {
    let level: Int
    let accentColor: Color
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text("H\(level)")
                .font(.system(size: 11, weight: isHovered || level <= 2 ? .semibold : .regular))
                .foregroundStyle(isHovered ? accentColor : .primary)
                .frame(width: 26, height: 24)
                .background {
                    Circle()
                        .fill(accentColor.opacity(isHovered ? 0.18 : 0.0))
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .help("Titre \(level)")
    }
}

private struct ValentinePaletteButton: View {
    let systemImage: String
    let help: String
    let isActive: Bool
    var isDisabled: Bool = false
    let accentColor: Color
    let action: () -> Void

    @State private var isHovered = false

    private var iconColor: Color {
        if isDisabled {
            return .secondary.opacity(0.45)
        }
        if isActive || isHovered {
            return accentColor
        }
        return .primary
    }

    private var badgeOpacity: Double {
        if isDisabled {
            return 0.0
        }
        if isActive {
            return isHovered ? 0.24 : 0.16
        }
        return isHovered ? 0.12 : 0.0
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
        .disabled(isDisabled)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
        .help(help)
    }
}
