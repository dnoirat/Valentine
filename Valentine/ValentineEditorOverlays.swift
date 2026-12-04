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

// MARK: - Style unifié des surfaces flottantes selon le thème actif

private struct ValentineFloatingChromeStyle {
    let isSystem: Bool
    let fillColor: Color
    let borderColor: Color
    let textColor: Color
    let secondaryTextColor: Color
    let accentColor: Color
    let hoverFillColor: Color
    let hoverIconColor: Color
    let activeFillColor: Color
    let activeIconColor: Color
    let dividerOpacity: Double
    let shadowOpacity: Double

    init(typography: ValentineTypographySettings) {
        let preset = typography.backgroundPreset
        let snapshot = typography.snapshot
        let accent = Color(nsColor: snapshot.accentColor)
        self.isSystem = (preset == .system)
        self.accentColor = accent

        switch preset {
        case .dosBlue:
            let dosBg = Color(red: 0.0, green: 0.0, blue: 0.667)
            let yellowHighlight = Color(red: 1.0, green: 1.0, blue: 0.333)
            self.fillColor = snapshot.floatingBarBackgroundColor
            self.borderColor = snapshot.floatingBarBorderColor
            self.textColor = Color(nsColor: snapshot.textColor)
            self.secondaryTextColor = Color(nsColor: snapshot.secondaryTextColor)
            self.hoverFillColor = accent
            self.hoverIconColor = dosBg
            self.activeFillColor = yellowHighlight
            self.activeIconColor = dosBg
            self.dividerOpacity = 0.55
            self.shadowOpacity = 0.35

        case .wordStar:
            let wsBlack = Color.black
            self.fillColor = snapshot.floatingBarBackgroundColor
            self.borderColor = snapshot.floatingBarBorderColor
            self.textColor = Color(nsColor: snapshot.textColor)
            self.secondaryTextColor = Color(nsColor: snapshot.secondaryTextColor)
            self.hoverFillColor = Color(white: 0.84)
            self.hoverIconColor = wsBlack
            self.activeFillColor = accent
            self.activeIconColor = wsBlack
            self.dividerOpacity = 0.55
            self.shadowOpacity = 0.35

        case .greenPhosphor:
            let crtBg = Color(red: 0.020, green: 0.047, blue: 0.024)
            let phosphor = Color(red: 0.200, green: 1.0, blue: 0.400)
            self.fillColor = snapshot.floatingBarBackgroundColor
            self.borderColor = snapshot.floatingBarBorderColor
            self.textColor = Color(nsColor: snapshot.textColor)
            self.secondaryTextColor = Color(nsColor: snapshot.secondaryTextColor)
            self.hoverFillColor = phosphor
            self.hoverIconColor = crtBg
            self.activeFillColor = accent
            self.activeIconColor = crtBg
            self.dividerOpacity = 0.55
            self.shadowOpacity = 0.35

        case .amberTerminal:
            let crtBg = Color(red: 0.059, green: 0.035, blue: 0.008)
            let amber = Color(red: 1.0, green: 0.690, blue: 0.0)
            self.fillColor = snapshot.floatingBarBackgroundColor
            self.borderColor = snapshot.floatingBarBorderColor
            self.textColor = Color(nsColor: snapshot.textColor)
            self.secondaryTextColor = Color(nsColor: snapshot.secondaryTextColor)
            self.hoverFillColor = amber
            self.hoverIconColor = crtBg
            self.activeFillColor = accent
            self.activeIconColor = crtBg
            self.dividerOpacity = 0.55
            self.shadowOpacity = 0.35

        case .macintosh1984:
            self.fillColor = snapshot.floatingBarBackgroundColor
            self.borderColor = snapshot.floatingBarBorderColor
            self.textColor = Color(nsColor: snapshot.textColor)
            self.secondaryTextColor = Color(nsColor: snapshot.secondaryTextColor)
            self.hoverFillColor = .black
            self.hoverIconColor = .white
            self.activeFillColor = .black
            self.activeIconColor = .white
            self.dividerOpacity = 0.38
            self.shadowOpacity = 0.12

        case .valentine:
            self.fillColor = snapshot.floatingBarBackgroundColor
            self.borderColor = snapshot.floatingBarBorderColor
            self.textColor = Color(nsColor: snapshot.textColor)
            self.secondaryTextColor = Color(nsColor: snapshot.secondaryTextColor)
            self.hoverFillColor = accent
            self.hoverIconColor = .white
            self.activeFillColor = accent
            self.activeIconColor = .white
            self.dividerOpacity = 0.38
            self.shadowOpacity = 0.12

        case .system:
        // Effet vidéo inverse dynamique (noir sur blanc en mode clair, blanc sur noir en mode sombre)
            let inverseBg = Color(nsColor: .labelColor)
            let inverseFg = Color(nsColor: .windowBackgroundColor)

            self.fillColor = Color(nsColor: .windowBackgroundColor)
            self.borderColor = Color(nsColor: .separatorColor)
            self.textColor = .primary
            self.secondaryTextColor = .secondary
            self.hoverFillColor = inverseBg.opacity(0.85)
            self.hoverIconColor = inverseFg
            self.activeFillColor = inverseBg
            self.activeIconColor = inverseFg
            self.dividerOpacity = 0.35
            self.shadowOpacity = 0.14
        }
    }
}



struct ValentineEmptyEditorView: View {
    @ObservedObject private var typography = ValentineTypographySettings.shared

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
                        .shadow(
                            color: Color.black.opacity(0.28),
                            radius: 14,
                            x: 0,
                            y: 8
                        )
                        .accessibilityHidden(true)
                }

                VStack(spacing: 8) {
                    Text("VALENTINE")
                        .font(Font(snapshot.fontFamily.makeFont(size: 40, weight: .bold)))
                        .tracking(6)
                        .foregroundStyle(olivettiRed)
                        .accessibilityLabel("Valentine")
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

    private var chrome: ValentineFloatingChromeStyle {
        ValentineFloatingChromeStyle(typography: typography)
    }

    var body: some View {
        let style = chrome

        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isHovered ? style.accentColor : style.textColor)
                .frame(width: 34, height: 34)
                .background {
                    if style.isSystem {
                        GlassEffectContainer(spacing: 4) {
                            Circle()
                                .fill(.clear)
                                .glassEffect(.regular.interactive(), in: .circle)
                        }
                        .allowsHitTesting(false)
                    } else {
                        Circle()
                            .fill(style.fillColor)
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        isHovered ? style.accentColor : style.borderColor,
                                        lineWidth: 1
                                    )
                            )
                    }
                }
                .shadow(color: Color.black.opacity(style.shadowOpacity), radius: 10, x: 0, y: 4)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
        .accessibilityLabel("Quitter le mode focus")
        .help("Quitter le mode focus (⇧⌘F)")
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

    private var chrome: ValentineFloatingChromeStyle {
        ValentineFloatingChromeStyle(typography: typography)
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
        let style = chrome

        HStack(spacing: 2) {
            ForEach(inlineItems) { item in
                ValentinePaletteButton(
                    systemImage: item.systemImage,
                    help: item.help,
                    isActive: item.isActive,
                    isDisabled: item.isDisabled,
                    style: style
                ) {
                    overlay.apply(item.action)
                }
            }

            Rectangle()
                .fill(style.borderColor == .clear ? Color.primary.opacity(style.dividerOpacity) : style.borderColor)
                .frame(width: 1, height: 16)
                .padding(.horizontal, 4)

            ValentineHeadingHoverButton(style: style) { level in
                overlay.apply(.heading(level: level))
            }

            ForEach(blockItems) { item in
                ValentinePaletteButton(
                    systemImage: item.systemImage,
                    help: item.help,
                    isActive: item.isActive,
                    isDisabled: item.isDisabled,
                    style: style
                ) {
                    overlay.apply(item.action)
                }
            }

            ValentinePaletteButton(
                systemImage: "photo",
                help: "Insérer une image (⇧⌘I)",
                isActive: false,
                isDisabled: false,
                style: style
            ) {
                overlay.insertImage()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background {
            if style.isSystem {
                GlassEffectContainer(spacing: 4) {
                    Capsule()
                        .fill(.clear)
                        .glassEffect(.regular.interactive(), in: .capsule)
                }
                .allowsHitTesting(false)
            } else {
                Capsule()
                    .fill(style.fillColor)
                    .overlay(
                        Capsule()
                            .strokeBorder(style.borderColor, lineWidth: 1)
                    )
            }
        }
        .shadow(color: Color.black.opacity(style.shadowOpacity), radius: 12, x: 0, y: 4)
    }
}

private struct ValentineHeadingHoverButton: View {
    let style: ValentineFloatingChromeStyle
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
                .font(.system(size: 12, weight: isMenuVisible ? .semibold : .regular))
                .foregroundStyle(isMenuVisible ? style.hoverIconColor : style.textColor)
                .frame(width: 30, height: 28)
                .background {
                    Circle()
                        .fill(isMenuVisible ? style.hoverFillColor : .clear)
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
                                style: style
                            ) {
                                closeImmediately()
                                onSelectLevel(level)
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background {
                        if style.isSystem {
                            GlassEffectContainer(spacing: 2) {
                                Capsule()
                                    .fill(.clear)
                                    .glassEffect(.regular.interactive(), in: .capsule)
                            }
                            .allowsHitTesting(false)
                        } else {
                            Capsule()
                                .fill(style.fillColor)
                                .overlay(
                                    Capsule()
                                        .strokeBorder(style.borderColor, lineWidth: 1)
                                )
                        }
                    }
                    .shadow(color: Color.black.opacity(style.shadowOpacity), radius: 10, x: 0, y: 4)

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
    let style: ValentineFloatingChromeStyle
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text("H\(level)")
                .font(.system(size: 11, weight: isHovered || level <= 2 ? .semibold : .regular))
                .foregroundStyle(isHovered ? style.hoverIconColor : style.textColor)
                .frame(width: 26, height: 24)
                .background {
                    Circle()
                        .fill(isHovered ? style.hoverFillColor : .clear)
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
    let style: ValentineFloatingChromeStyle
    let action: () -> Void

    @State private var isHovered = false

    private var iconColor: Color {
        if isDisabled {
            return style.secondaryTextColor.opacity(0.45)
        }
        if isActive {
            return style.activeIconColor
        }
        if isHovered {
            return style.hoverIconColor
        }
        return style.textColor
    }

    private var fillBackground: Color {
        if isDisabled {
            return .clear
        }
        if isActive {
            return style.activeFillColor
        }
        if isHovered {
            return style.hoverFillColor
        }
        return .clear
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: isActive || isHovered ? .semibold : .regular))
                .foregroundStyle(iconColor)
                .frame(width: 30, height: 28)
                .background {
                    Circle()
                        .fill(fillBackground)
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
// MARK: - Indicateur discret d'objectif et de Pomodoro (bas droite de l'éditeur)

struct ValentineEditorStatusHUD: View {
    let text: String

    @ObservedObject private var typography = ValentineTypographySettings.shared
    @ObservedObject private var pomodoro = ValentinePomodoroTimer.shared

    @AppStorage("valentine.goal.isEnabled") private var isGoalEnabled: Bool = true
    @AppStorage("valentine.goal.unit") private var goalUnitRaw: String = ValentineGoalUnit.words.rawValue
    @AppStorage("valentine.goal.target") private var goalTarget: Int = 1_000

    @State private var currentCount: Int = 0
    @State private var countWorkItem: DispatchWorkItem?
    @State private var isHovered: Bool = false

    private var chrome: ValentineFloatingChromeStyle {
        ValentineFloatingChromeStyle(typography: typography)
    }

    private var goalUnit: ValentineGoalUnit {
        ValentineGoalUnit(rawValue: goalUnitRaw) ?? .words
    }

    private var shouldShowPomodoro: Bool {
        pomodoro.isRunning
            || pomodoro.isCompletedAlertVisible
            || pomodoro.remainingSeconds < Int(ValentinePomodoroTimer.defaultDuration)
    }

    private var isVisible: Bool {
        isGoalEnabled || shouldShowPomodoro
    }

    var body: some View {
        let style = chrome
        let safeTarget = max(1, goalTarget)
        let rawRatio = Double(currentCount) / Double(safeTarget)
        let clampedProgress = min(max(rawRatio, 0), 1)
        let percentage = Int((rawRatio * 100).rounded(.down))
        let isGoalCompleted = currentCount >= safeTarget
        let goalRingColor = isGoalCompleted ? Color(nsColor: .systemGreen) : style.accentColor
        let pomodoroColor = pomodoro.isCompletedAlertVisible ? Color(nsColor: .systemGreen) : style.accentColor

        Group {
            if isVisible {
                HStack(spacing: 10) {
                    if isGoalEnabled {
                        HStack(spacing: 6) {
                            ZStack {
                                Circle()
                                    .stroke(style.secondaryTextColor.opacity(0.28), lineWidth: 2.2)

                                Circle()
                                    .trim(from: 0, to: clampedProgress)
                                    .stroke(
                                        goalRingColor,
                                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                                    )
                                    .rotationEffect(.degrees(-90))
                                    .animation(.easeOut(duration: 0.25), value: clampedProgress)

                                if isGoalCompleted {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 7.5, weight: .bold))
                                        .foregroundStyle(goalRingColor)
                                }
                            }
                            .frame(width: 15, height: 15)

                            Text(isHovered ? "\(currentCount) / \(safeTarget)" : "\(percentage) %")
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(isGoalCompleted ? goalRingColor : style.textColor)
                        }
                        .help("Objectif : \(currentCount) / \(safeTarget) \(goalUnit == .words ? "mots" : "signes")")
                    }

                    if isGoalEnabled && shouldShowPomodoro {
                        Rectangle()
                            .fill(style.borderColor == .clear ? Color.primary.opacity(0.18) : style.borderColor)
                            .frame(width: 1, height: 12)
                    }

                    if shouldShowPomodoro {
                        Button {
                            if pomodoro.isCompletedAlertVisible {
                                pomodoro.reset()
                            } else {
                                pomodoro.toggleStartPause()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                ZStack {
                                    Circle()
                                        .stroke(style.secondaryTextColor.opacity(0.28), lineWidth: 2.2)

                                    Circle()
                                        .trim(from: 0, to: pomodoro.progress)
                                        .stroke(
                                            pomodoroColor,
                                            style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                                        )
                                        .rotationEffect(.degrees(-90))
                                        .animation(.linear(duration: 0.2), value: pomodoro.progress)

                                    Image(systemName: pomodoro.isCompletedAlertVisible ? "bell.fill" : (pomodoro.isRunning ? "timer" : "pause.fill"))
                                        .font(.system(size: 7, weight: .bold))
                                        .foregroundStyle(pomodoroColor)
                                }
                                .frame(width: 15, height: 15)

                                Text(pomodoro.isCompletedAlertVisible ? "Terminé" : pomodoro.formattedRemaining)
                                    .font(.system(size: 11, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(pomodoro.isCompletedAlertVisible ? pomodoroColor : style.textColor)
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(pomodoro.isCompletedAlertVisible ? "Session terminée — cliquer pour réinitialiser" : (pomodoro.isRunning ? "Mettre le Pomodoro en pause" : "Reprendre le Pomodoro"))
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background {
                    if style.isSystem {
                        Capsule()
                            .fill(.regularMaterial)
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
                            )
                    } else {
                        Capsule()
                            .fill(style.fillColor)
                            .overlay(
                                Capsule()
                                    .strokeBorder(style.borderColor, lineWidth: 1)
                            )
                    }
                }
                .shadow(color: Color.black.opacity(0.14), radius: 8, x: 0, y: 3)
                .opacity(isHovered || pomodoro.isCompletedAlertVisible ? 1.0 : 0.92)
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.14)) {
                        isHovered = hovering
                    }
                }
            }
        }
        .onAppear {
            updateCountImmediately(from: text)
        }
        .onChange(of: text) { _, newText in
            scheduleCountUpdate(from: newText)
        }
        .onChange(of: goalUnitRaw) { _, _ in
            updateCountImmediately(from: text)
        }
        .onDisappear {
            countWorkItem?.cancel()
            countWorkItem = nil
        }
    }

    private func updateCountImmediately(from source: String) {
        countWorkItem?.cancel()
        countWorkItem = nil
        let stats = ValentineDocumentStatistics.compute(from: source)
        currentCount = (goalUnit == .words) ? stats.words : stats.characters
    }

    private func scheduleCountUpdate(from source: String) {
        countWorkItem?.cancel()
        let unit = goalUnit
        let workItem = DispatchWorkItem {
            let stats = ValentineDocumentStatistics.compute(from: source)
            let value = (unit == .words) ? stats.words : stats.characters
            DispatchQueue.main.async {
                self.currentCount = value
            }
        }
        countWorkItem = workItem
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.15, execute: workItem)
    }
}
