import SwiftUI
import AppKit
import Combine
import PDFKit
import WebKit
import UniformTypeIdentifiers

extension Notification.Name {
    static let valentineNewDocument = Notification.Name("valentineNewDocument")
    static let valentineFormatBold = Notification.Name("valentineFormatBold")
    static let valentineFormatItalic = Notification.Name("valentineFormatItalic")
    static let valentineFormatUnderline = Notification.Name("valentineFormatUnderline")
    static let valentineFormatStrikethrough = Notification.Name("valentineFormatStrikethrough")
    static let valentineFormatHighlight = Notification.Name("valentineFormatHighlight")
    static let valentineFormatInlineCode = Notification.Name("valentineFormatInlineCode")
    static let valentineFormatCodeBlock = Notification.Name("valentineFormatCodeBlock")
    static let valentineFormatHeading = Notification.Name("valentineFormatHeading")
    static let valentineFormatBlockquote = Notification.Name("valentineFormatBlockquote")
    static let valentineFormatBulletList = Notification.Name("valentineFormatBulletList")
    static let valentineFormatNumberedList = Notification.Name("valentineFormatNumberedList")
    static let valentineFormatLink = Notification.Name("valentineFormatLink")
    static let valentineFormatHorizontalRule = Notification.Name("valentineFormatHorizontalRule")
    static let valentineFormatTable = Notification.Name("valentineFormatTable")
    static let valentineFormatFootnote = Notification.Name("valentineFormatFootnote")
    static let valentineFormatComment = Notification.Name("valentineFormatComment")
    static let valentineInsertImage = Notification.Name("valentineInsertImage")
    static let valentineToggleLeftSidebar = Notification.Name("valentineToggleLeftSidebar")
    static let valentineToggleRightSidebar = Notification.Name("valentineToggleRightSidebar")
    static let valentineToggleFocusMode = Notification.Name("valentineToggleFocusMode")
    static let valentineTogglePreview = Notification.Name("valentineTogglePreview")
    static let valentineToggleRawMode = Notification.Name("valentineToggleRawMode")
    static let valentineNavigateToRange = Notification.Name("valentineNavigateToRange")
    static let valentineEditorSelectionDidChange = Notification.Name("valentineEditorSelectionDidChange")
    static let valentineExportHTML = Notification.Name("valentineExportHTML")
    static let valentineExportPDF = Notification.Name("valentineExportPDF")
    static let valentineExportTXT = Notification.Name("valentineExportTXT")
    static let valentineFormatTaskList = Notification.Name("valentineFormatTaskList")
    static let valentinePrintDocument = Notification.Name("valentinePrintDocument")
    static let valentineShowFind = Notification.Name("valentineShowFind")
    static let valentineShowFindAndReplace = Notification.Name("valentineShowFindAndReplace")
    static let valentineFindNext = Notification.Name("valentineFindNext")
    static let valentineFindPrevious = Notification.Name("valentineFindPrevious")
    static let valentineUseSelectionForFind = Notification.Name("valentineUseSelectionForFind")
    static let valentineShowQuickHeadingJump = Notification.Name("valentineShowQuickHeadingJump")
}

final class ValentineWorkspaceDocumentState: ObservableObject {
    @Published var activeFileURL: URL?
    @Published var editorText: String = ""
    @Published var inspectorText: String = ""
    @Published var isModified: Bool = false

    private var contentCache: [URL: String] = [:]
    private var saveWorkItem: DispatchWorkItem?
    private var inspectorWorkItem: DispatchWorkItem?

    var isActiveFileImage: Bool {
        guard let url = activeFileURL else { return false }
        return ValentineImageStore.isSupportedImageURL(url)
    }

    var isActiveFileHTML: Bool {
        guard let url = activeFileURL else { return false }
        return ValentineWorkspaceManager.isHTMLFileURL(url)
    }

    var isActiveFilePDF: Bool {
        guard let url = activeFileURL else { return false }
        return ValentineWorkspaceManager.isPDFFileURL(url)
    }

    var isActiveFileReadOnlyMedia: Bool {
        isActiveFileImage || isActiveFileHTML || isActiveFilePDF
    }

    func updateTextFromEditor(_ newValue: String) {
        guard !isActiveFileReadOnlyMedia else { return }
        editorText = newValue
        scheduleInspectorUpdate(with: newValue)
        if let url = activeFileURL {
            contentCache[url.standardizedFileURL] = newValue
            scheduleFileSave()
        }
    }

    func createNewDocument(presentingWindow: NSWindow?) {
        let panel = NSSavePanel()
        panel.title = "Nouveau document"
        panel.prompt = "Créer"
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.init(filenameExtension: "md") ?? .plainText]
        panel.nameFieldStringValue = "Sans titre.md"

        let rootURL = ValentineWorkspaceManager.shared.rootFolderURL
        if let rootURL {
            panel.directoryURL = rootURL
        }

        let handleURL: (URL) -> Void = { [weak self] destinationURL in
            guard let self else { return }
            self.flushFileSave(synchronous: true)
            try? "".write(to: destinationURL, atomically: true, encoding: .utf8)
            let standardized = destinationURL.standardizedFileURL
            self.contentCache[standardized] = ""
            self.activeFileURL = destinationURL
            self.editorText = ""
            self.inspectorText = ""
            self.isModified = false
        }

        if let presentingWindow {
            panel.beginSheetModal(for: presentingWindow) { response in
                guard response == .OK, let url = panel.url else { return }
                DispatchQueue.main.async {
                    handleURL(url)
                }
            }
        } else if panel.runModal() == .OK, let url = panel.url {
            handleURL(url)
        }
    }

    func loadFile(_ url: URL) {
        let standardizedURL = url.standardizedFileURL
        if activeFileURL?.standardizedFileURL == standardizedURL {
            return
        }

        flushFileSave(synchronous: false)
        activeFileURL = url
        isModified = false

        if ValentineImageStore.isSupportedImageURL(url)
            || ValentineWorkspaceManager.isExportedDocumentURL(url) {
            inspectorWorkItem?.cancel()
            inspectorWorkItem = nil
            editorText = ""
            inspectorText = ""
            return
        }

        if let cached = contentCache[standardizedURL] {
            editorText = cached
            scheduleInspectorUpdate(with: cached)
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let diskContent = try? String(contentsOf: url, encoding: .utf8) else { return }
            DispatchQueue.main.async {
                guard let self else { return }
                self.contentCache[standardizedURL] = diskContent
                guard self.activeFileURL?.standardizedFileURL == standardizedURL else { return }
                self.editorText = diskContent
                self.scheduleInspectorUpdate(with: diskContent)
            }
        }
    }

    func scheduleInspectorUpdate(with newText: String) {
        inspectorWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.inspectorText = newText
        }
        inspectorWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: workItem)
    }

    func scheduleFileSave() {
        guard activeFileURL != nil, !isActiveFileReadOnlyMedia else { return }
        saveWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.flushFileSave(synchronous: false)
        }
        saveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: workItem)
    }

    func flushFileSave(synchronous: Bool) {
        let hadPendingSave = saveWorkItem != nil
        saveWorkItem?.cancel()
        saveWorkItem = nil

        guard hadPendingSave, let url = activeFileURL, !isActiveFileReadOnlyMedia else { return }
        var contentToSave = editorText
        ValentineImageStore.shared.migrateDraftImagesIfNeeded(in: &contentToSave, savedDocumentURL: url)
        if contentToSave != editorText {
            editorText = contentToSave
        }
        contentCache[url.standardizedFileURL] = contentToSave
        isModified = false

        if synchronous {
            try? contentToSave.write(to: url, atomically: true, encoding: .utf8)
        } else {
            DispatchQueue.global(qos: .utility).async {
                try? contentToSave.write(to: url, atomically: true, encoding: .utf8)
            }
        }
    }

    func handleItemRenamed(from oldURL: URL, to newURL: URL) {
        let oldStandardized = oldURL.standardizedFileURL
        let newStandardized = newURL.standardizedFileURL

        if let cached = contentCache.removeValue(forKey: oldStandardized) {
            contentCache[newStandardized] = cached
        } else {
            let oldPrefix = oldStandardized.path + "/"
            let matchingKeys = contentCache.keys.filter { $0.path.hasPrefix(oldPrefix) }
            for key in matchingKeys {
                if let cached = contentCache.removeValue(forKey: key) {
                    let relativePath = String(key.path.dropFirst(oldPrefix.count))
                    let updatedKey = newStandardized.appendingPathComponent(relativePath).standardizedFileURL
                    contentCache[updatedKey] = cached
                }
            }
        }

        guard let currentURL = activeFileURL else { return }
        let currentPath = currentURL.standardizedFileURL.path
        let oldPath = oldStandardized.path

        if currentPath == oldPath {
            activeFileURL = newURL
        } else if currentPath.hasPrefix(oldPath + "/") {
            let relativePath = String(currentPath.dropFirst(oldPath.count + 1))
            activeFileURL = newURL.appendingPathComponent(relativePath)
        }
    }

    func handleItemDeleted(at deletedURL: URL) {
        let deletedStandardized = deletedURL.standardizedFileURL
        let deletedPath = deletedStandardized.path
        let deletedPrefix = deletedPath + "/"

        contentCache.removeValue(forKey: deletedStandardized)
        let matchingKeys = contentCache.keys.filter { $0.path.hasPrefix(deletedPrefix) }
        for key in matchingKeys {
            contentCache.removeValue(forKey: key)
        }

        guard let currentURL = activeFileURL else { return }
        let currentPath = currentURL.standardizedFileURL.path

        if currentPath == deletedPath || currentPath.hasPrefix(deletedPrefix) {
            saveWorkItem?.cancel()
            saveWorkItem = nil
            inspectorWorkItem?.cancel()
            inspectorWorkItem = nil
            activeFileURL = nil
            editorText = ""
            inspectorText = ""
            isModified = false
        }
    }
}

private struct ValentineHTMLFileViewer: NSViewRepresentable {
    let fileURL: URL
    let backgroundColor: NSColor
    let appearance: NSAppearance?

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.preferences.isElementFullscreenEnabled = false

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.appearance = appearance
        webView.underPageBackgroundColor = backgroundColor
        loadFile(into: webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        if webView.appearance?.name != appearance?.name {
            webView.appearance = appearance
        }
        webView.underPageBackgroundColor = backgroundColor
        if webView.url?.standardizedFileURL != fileURL.standardizedFileURL {
            loadFile(into: webView)
        }
    }

    private func loadFile(into webView: WKWebView) {
        let readAccessRoot = fileURL.deletingLastPathComponent()
        webView.loadFileURL(fileURL, allowingReadAccessTo: readAccessRoot)
    }
}

private struct ValentinePDFFileViewer: NSViewRepresentable {
    let fileURL: URL
    let backgroundColor: NSColor
    let appearance: NSAppearance?

    func makeNSView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displaysPageBreaks = true
        pdfView.backgroundColor = backgroundColor
        pdfView.appearance = appearance
        pdfView.document = PDFDocument(url: fileURL)
        return pdfView
    }

    func updateNSView(_ pdfView: PDFView, context: Context) {
        if pdfView.appearance?.name != appearance?.name {
            pdfView.appearance = appearance
        }
        pdfView.backgroundColor = backgroundColor
        if pdfView.document?.documentURL?.standardizedFileURL != fileURL.standardizedFileURL {
            pdfView.document = PDFDocument(url: fileURL)
        }
    }
}

private struct ValentineEditorPaneContainer: View {
    @ObservedObject var documentState: ValentineWorkspaceDocumentState
    @ObservedObject private var typography = ValentineTypographySettings.shared
    let isFocusModeEnabled: Bool
    let isPreviewModeEnabled: Bool
    let isRawModeEnabled: Bool
    let isRightSidebarPresented: Bool
    let canPreviewActiveFile: Bool
    let onTogglePreviewMode: () -> Void
    let onToggleRawMode: () -> Void
    
    @State private var scrollProgress: Double = 0
    
    private var activeTextBinding: Binding<String> {
        Binding(
            get: { documentState.editorText },
            set: { documentState.updateTextFromEditor($0) }
        )
    }
    
    private var isTextDocumentActive: Bool {
        documentState.activeFileURL != nil && !documentState.isActiveFileReadOnlyMedia
    }
    
    var body: some View {
        ZStack(alignment: .topTrailing) {
            ValentineEditorView(
                text: activeTextBinding,
                isModified: $documentState.isModified,
                fileURL: isTextDocumentActive ? documentState.activeFileURL : nil,
                isFocusModeEnabled: isFocusModeEnabled,
                isPreviewModeEnabled: isPreviewModeEnabled,
                isRawModeEnabled: isRawModeEnabled,
                scrollProgress: $scrollProgress
            )
            .scrollEdgeEffectStyle(.hard, for: .top)
            .opacity(isTextDocumentActive && !isPreviewModeEnabled ? 1 : 0)
            .allowsHitTesting(isTextDocumentActive && !isPreviewModeEnabled)
            
            if isTextDocumentActive && isPreviewModeEnabled {
                ValentineMarkdownPreviewView(
                    markdown: documentState.editorText,
                    documentTitle: documentState.activeFileURL?.deletingPathExtension().lastPathComponent ?? "Document",
                    sourceFileURL: documentState.activeFileURL,
                    scrollProgress: scrollProgress,
                    onScrollProgressChanged: { newProgress in
                        scrollProgress = newProgress
                    }
                )
                .transition(.opacity)
                .zIndex(15)
            }
            
            if let activeURL = documentState.activeFileURL {
                if documentState.isActiveFileImage {
                    ValentineImagePreviewView(imageURL: activeURL)
                } else if documentState.isActiveFileHTML {
                    ValentineHTMLFileViewer(
                        fileURL: activeURL,
                        backgroundColor: ValentinePalette.backgroundNS,
                        appearance: typography.effectiveAppearance
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if documentState.isActiveFilePDF {
                    ValentinePDFFileViewer(
                        fileURL: activeURL,
                        backgroundColor: ValentinePalette.backgroundNS,
                        appearance: typography.effectiveAppearance
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ValentineEmptyEditorView()
            }
            
            if !isFocusModeEnabled {
                LinearGradient(
                    colors: [
                        Color(nsColor: ValentinePalette.backgroundNS).opacity(0.72),
                        Color(nsColor: ValentinePalette.backgroundNS).opacity(0.55),
                        Color(nsColor: ValentinePalette.backgroundNS).opacity(0.50)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 52)
                .allowsHitTesting(false)
                .zIndex(30)
            }
            
            if !isFocusModeEnabled {
                HStack(spacing: 8) {
                    ValentineTitlebarCircleButton(
                        systemImage: isRawModeEnabled ? "doc.plaintext.fill" : "doc.plaintext",
                        isActive: isRawModeEnabled,
                        isEnabled: canPreviewActiveFile && !isPreviewModeEnabled,
                        helpText: isRawModeEnabled ? "Revenir à l'éditeur enrichi (⌘⌥R)" : "Afficher le texte brut (⌘⌥R)",
                        action: onToggleRawMode
                    )
                    
                    ValentineTitlebarCircleButton(
                        systemImage: isPreviewModeEnabled ? "pencil" : "play.fill",
                        isActive: isPreviewModeEnabled,
                        isEnabled: canPreviewActiveFile,
                        helpText: isPreviewModeEnabled ? "Revenir à l'éditeur (⌘R)" : "Aperçu du document interprété (⌘R)",
                        action: onTogglePreviewMode
                    )
                }
                .padding(.top, 8)
                .padding(.trailing, isRightSidebarPresented ? 24 : 66)
                .animation(.easeInOut(duration: 0.18), value: isRightSidebarPresented)
                .zIndex(40)
            }
        }
        .ignoresSafeArea(.container, edges: .top)
    }
}

private struct ValentineTitlebarCircleButton: View {
    let systemImage: String
    let isActive: Bool
    let isEnabled: Bool
    let helpText: String
    let action: () -> Void

    @State private var isHovered = false

    private var iconColor: Color {
        if !isEnabled {
            return .secondary.opacity(0.45)
        }
        if isActive || isHovered {
            return ValentinePalette.accent
        }
        return .primary
    }

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(iconColor)
            .frame(width: 36, height: 36)
            .background {
                GlassEffectContainer(spacing: 4) {
                    Circle()
                        .fill(.clear)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .allowsHitTesting(false)
            }
            .overlay {
                ValentineTitlebarHitInterceptor(
                    isEnabled: isEnabled,
                    onHoverChanged: { hovering in
                        withAnimation(.easeOut(duration: 0.14)) {
                            isHovered = hovering
                        }
                    },
                    onClick: action
                )
            }
            .contentShape(Circle())
            .help(helpText)
    }
}

private struct ValentineInspectorPaneContainer: View {
    @ObservedObject var documentState: ValentineWorkspaceDocumentState

    var body: some View {
        ValentineRightSidebarView(text: documentState.inspectorText)
    }
}

private struct ValentineSidebarCommandsContext {
    let isLeftSidebarVisible: Bool
    let isRightSidebarVisible: Bool
    let isFocusModeEnabled: Bool
    let isPreviewModeEnabled: Bool
    let isRawModeEnabled: Bool
    let canPreviewActiveFile: Bool
    let toggleLeftSidebar: () -> Void
    let toggleRightSidebar: () -> Void
    let togglePreviewMode: () -> Void
    let toggleRawMode: () -> Void
    let toggleFocusMode: () -> Void
}

private struct ValentineSidebarCommandsKey: FocusedValueKey {
    typealias Value = ValentineSidebarCommandsContext
}

private extension FocusedValues {
    var sidebarCommands: ValentineSidebarCommandsContext? {
        get { self[ValentineSidebarCommandsKey.self] }
        set { self[ValentineSidebarCommandsKey.self] = newValue }
    }
}

struct ValentineMainView: View {
    @StateObject private var documentState = ValentineWorkspaceDocumentState()
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var isRightSidebarPresented: Bool = true
    @State private var savedFormattingBarVisible: Bool = true
    @State private var isFocusModeEnabled: Bool = false
    @State private var isPreviewModeEnabled: Bool = false
    @State private var savedColumnVisibility: NavigationSplitViewVisibility = .all
    @State private var savedRightSidebarPresented: Bool = true
    @State private var hostedWindow: NSWindow?
    @ObservedObject private var typography = ValentineTypographySettings.shared

    private var canPreviewActiveFile: Bool {
        documentState.activeFileURL != nil && !documentState.isActiveFileReadOnlyMedia
    }

    private var isLeftSidebarVisible: Bool {
        columnVisibility != .detailOnly
    }

    var body: some View {
        splitWorkspaceView
            .focusedSceneValue(
                \.sidebarCommands,
                ValentineSidebarCommandsContext(
                    isLeftSidebarVisible: isLeftSidebarVisible,
                    isRightSidebarVisible: isRightSidebarPresented,
                    isFocusModeEnabled: isFocusModeEnabled,
                    isPreviewModeEnabled: isPreviewModeEnabled,
                    isRawModeEnabled: typography.isRawModeEnabled,
                    canPreviewActiveFile: canPreviewActiveFile,
                    toggleLeftSidebar: { toggleLeftSidebar() },
                    toggleRightSidebar: { toggleRightSidebar() },
                    togglePreviewMode: { togglePreviewMode() },
                    toggleRawMode: { toggleRawMode() },
                    toggleFocusMode: { setFocusMode(!isFocusModeEnabled) }
                )
            )
            .modifier(
                ValentineWorkspaceEventsModifier(
                    documentState: documentState,
                    hostedWindow: $hostedWindow,
                    isFocusModeEnabled: $isFocusModeEnabled,
                    isPreviewModeEnabled: $isPreviewModeEnabled,
                    isRawModeEnabled: $typography.isRawModeEnabled,
                    canPreviewActiveFile: canPreviewActiveFile,
                    onToggleLeftSidebar: { toggleLeftSidebar() },
                    onToggleRightSidebar: { toggleRightSidebar() },
                    onTogglePreviewMode: { togglePreviewMode() },
                    onToggleRawMode: { toggleRawMode() },
                    onSetFocusMode: { setFocusMode($0) },
                    onRestoreLayoutAfterFocusMode: { restoreLayoutAfterFocusMode() }
                )
            )
            .onAppear {
                applyWindowAppearance()
            }
            .onChange(of: typography.themeMode) { _, _ in
                applyWindowAppearance()
            }
            .onChange(of: hostedWindow) { _, _ in
                applyWindowAppearance()
            }
            .onReceive(
                DistributedNotificationCenter.default().publisher(
                    for: Notification.Name("AppleInterfaceThemeChangedNotification")
                )
            ) { _ in
                guard typography.themeMode == .automatic else { return }
                DispatchQueue.main.async {
                    applyWindowAppearance()
                }
                
            }
            .onReceive(
                            NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)
                        ) { _ in
                            applyWindowAppearance()
                        }
    }

    private func applyWindowAppearance() {
        let targetAppearance = typography.effectiveAppearance
        NSApp.appearance = targetAppearance

        guard let window = hostedWindow ?? NSApp.keyWindow else { return }

        window.appearance = targetAppearance
        window.contentView?.appearance = targetAppearance
        window.backgroundColor = ValentinePalette.backgroundNS
        window.isOpaque = true
        window.titlebarAppearsTransparent = true

        if let titlebarView = window.standardWindowButton(.closeButton)?.superview?.superview {
            titlebarView.appearance = targetAppearance
            titlebarView.needsDisplay = true
        }

        window.contentView?.needsLayout = true
        window.contentView?.needsDisplay = true
        window.toolbar?.validateVisibleItems()
    }

    private var splitWorkspaceView: some View {
            NavigationSplitView(columnVisibility: $columnVisibility) {
                ValentineLeftSidebarView(
                    activeFileURL: documentState.activeFileURL,
                    onSelectFile: { documentState.loadFile($0) },
                    onItemRenamed: { documentState.handleItemRenamed(from: $0, to: $1) },
                    onItemDeleted: { documentState.handleItemDeleted(at: $0) }
                )
            } detail: {
                ValentineEditorPaneContainer(
                    documentState: documentState,
                    isFocusModeEnabled: isFocusModeEnabled,
                    isPreviewModeEnabled: isPreviewModeEnabled,
                    isRawModeEnabled: typography.isRawModeEnabled,
                    isRightSidebarPresented: isRightSidebarPresented,
                    canPreviewActiveFile: canPreviewActiveFile,
                    onTogglePreviewMode: { togglePreviewMode() },
                    onToggleRawMode: { toggleRawMode() }
                )
            }
            .navigationTitle(documentState.activeFileURL?.lastPathComponent ?? "Valentine")
            .inspector(isPresented: $isRightSidebarPresented) {
                ValentineInspectorPaneContainer(documentState: documentState)
            }
            .toolbar {
                if !isFocusModeEnabled {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            toggleRightSidebar()
                        } label: {
                            Image(systemName: "sidebar.right")
                        }
                        .help(isRightSidebarPresented ? "Masquer l'inspecteur" : "Afficher l'inspecteur")
                    }
                }
            }
            .toolbarBackground(.hidden, for: .windowToolbar)
        }

    private func toggleLeftSidebar() {
        withAnimation(.easeInOut(duration: 0.18)) {
            columnVisibility = isLeftSidebarVisible ? .detailOnly : .all
        }
    }

    private func toggleRightSidebar() {
        withAnimation(.easeInOut(duration: 0.18)) {
            isRightSidebarPresented.toggle()
        }
    }

    private func togglePreviewMode() {
        guard canPreviewActiveFile else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            isPreviewModeEnabled.toggle()
        }
    }

    private func toggleRawMode() {
        guard canPreviewActiveFile else { return }
        withAnimation(.easeInOut(duration: 0.16)) {
            if isPreviewModeEnabled {
                isPreviewModeEnabled = false
            }
            typography.isRawModeEnabled.toggle()
        }
    }

    private func setFocusMode(_ enabled: Bool) {
        guard isFocusModeEnabled != enabled else { return }
        let window = hostedWindow ?? NSApp.keyWindow

        if enabled {
            savedColumnVisibility = columnVisibility
            savedRightSidebarPresented = isRightSidebarPresented
            savedFormattingBarVisible = typography.isFormattingBarVisible

            withAnimation(.easeInOut(duration: 0.22)) {
                isFocusModeEnabled = true
                columnVisibility = .detailOnly
                isRightSidebarPresented = false
                typography.isFormattingBarVisible = false
            }

            if let window {
                window.titleVisibility = .hidden
                window.toolbar?.isVisible = false
                if !window.styleMask.contains(.fullScreen) {
                    window.toggleFullScreen(nil)
                }
            }
        } else {
            restoreLayoutAfterFocusMode()
            if let window, window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
            }
        }
    }

    private func restoreLayoutAfterFocusMode() {
        withAnimation(.easeInOut(duration: 0.22)) {
            isFocusModeEnabled = false
            columnVisibility = savedColumnVisibility
            isRightSidebarPresented = savedRightSidebarPresented
            typography.isFormattingBarVisible = savedFormattingBarVisible
        }
        if let window = hostedWindow ?? NSApp.keyWindow {
            window.titleVisibility = .visible
            window.toolbar?.isVisible = true
        }
    }
}

private struct ValentineWorkspaceEventsModifier: ViewModifier {
    @ObservedObject var documentState: ValentineWorkspaceDocumentState
    @Binding var hostedWindow: NSWindow?
    @Binding var isFocusModeEnabled: Bool
    @Binding var isPreviewModeEnabled: Bool
    @Binding var isRawModeEnabled: Bool
    let canPreviewActiveFile: Bool
    let onToggleLeftSidebar: () -> Void
    let onToggleRightSidebar: () -> Void
    let onTogglePreviewMode: () -> Void
    let onToggleRawMode: () -> Void
    let onSetFocusMode: (Bool) -> Void
    let onRestoreLayoutAfterFocusMode: () -> Void

    private var isTargetWindowActive: Bool {
        hostedWindow == nil || hostedWindow == NSApp.keyWindow
    }

    func body(content: Content) -> some View {
            let base = content
                .background(
                    ValentineWindowResolver { window in
                        if hostedWindow !== window {
                            hostedWindow = window
                        }
                    }
                )
                .onChange(of: documentState.activeFileURL) { _, _ in
                    if documentState.activeFileURL == nil || documentState.isActiveFileReadOnlyMedia {
                        isPreviewModeEnabled = false
                        isRawModeEnabled = false
                    }
                }
                .onOpenURL { url in
                    documentState.loadFile(url)
                }
                .onDisappear {
                    documentState.flushFileSave(synchronous: true)
                }

            return applyNotifications(to: base)
        }

        @ViewBuilder
        private func applyNotifications<Content: View>(to content: Content) -> some View {
            content
                .onReceive(NotificationCenter.default.publisher(for: .valentineNewDocument)) { _ in
                    guard isTargetWindowActive else { return }
                    let window = hostedWindow ?? NSApp.keyWindow
                    documentState.createNewDocument(presentingWindow: window)
                }
                .onReceive(NotificationCenter.default.publisher(for: .valentineToggleLeftSidebar)) { _ in
                    guard isTargetWindowActive, !isFocusModeEnabled else { return }
                    onToggleLeftSidebar()
                }
                .onReceive(NotificationCenter.default.publisher(for: .valentineToggleRightSidebar)) { _ in
                    guard isTargetWindowActive, !isFocusModeEnabled else { return }
                    onToggleRightSidebar()
                }
                .onReceive(NotificationCenter.default.publisher(for: .valentineTogglePreview)) { _ in
                    guard isTargetWindowActive, canPreviewActiveFile else { return }
                    onTogglePreviewMode()
                }
                .onReceive(NotificationCenter.default.publisher(for: .valentineToggleRawMode)) { _ in
                    guard isTargetWindowActive, canPreviewActiveFile else { return }
                    onToggleRawMode()
                }
                .onReceive(NotificationCenter.default.publisher(for: .valentineNavigateToRange)) { _ in
                    if isPreviewModeEnabled {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            isPreviewModeEnabled = false
                        }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .valentineToggleFocusMode)) { _ in
                    guard isTargetWindowActive else { return }
                    onSetFocusMode(!isFocusModeEnabled)
                }
                .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { notification in
                    guard let window = notification.object as? NSWindow,
                          window == hostedWindow,
                          isFocusModeEnabled else { return }
                    onRestoreLayoutAfterFocusMode()
                }
                .onReceive(NotificationCenter.default.publisher(for: .valentineExportHTML)) { _ in
                    exportActiveDocument(format: .html)
                }
                .onReceive(NotificationCenter.default.publisher(for: .valentineExportPDF)) { _ in
                    exportActiveDocument(format: .pdf)
                }
                .onReceive(NotificationCenter.default.publisher(for: .valentineExportTXT)) { _ in
                    exportActiveDocument(format: .txt)
                }
                .onReceive(NotificationCenter.default.publisher(for: .valentinePrintDocument)) { _ in
                    guard let window = hostedWindow ?? NSApp.keyWindow,
                          isTargetWindowActive,
                          canPreviewActiveFile else { return }
                    ValentineDocumentExporter.shared.printDocument(
                        markdown: documentState.editorText,
                        sourceURL: documentState.activeFileURL,
                        presentingWindow: window
                    )
                }
        }

        private func exportActiveDocument(format: ValentineExportFormat) {
            guard let window = hostedWindow ?? NSApp.keyWindow,
                  isTargetWindowActive,
                  canPreviewActiveFile else { return }
            ValentineDocumentExporter.shared.export(
                markdown: documentState.editorText,
                sourceURL: documentState.activeFileURL,
                format: format,
                presentingWindow: window
            )
        }
}

@main
struct ValentineApp: App {
    var body: some Scene {
        WindowGroup {
            ValentineMainView()
        }
        .commands {
            ValentineSidebarCommands()
            ValentineFileCommands()
            ValentinePrintCommands()
            ValentineFindCommands()
            ValentineViewCommands()
            ValentineMarkupCommands()
            ValentineGoToCommands()
        }

        Settings {
            ValentineSettingsView()
        }
    }
}

private struct ValentineGoToCommands: Commands {
    var body: some Commands {
        CommandMenu("Aller à") {
            Button("Aller au titre…") {
                NotificationCenter.default.post(
                    name: .valentineShowQuickHeadingJump,
                    object: nil
                )
            }
            .keyboardShortcut("j", modifiers: [.command])
        }
    }
}

private struct ValentineSidebarCommands: Commands {
    @FocusedValue(\.sidebarCommands) private var sidebarCommands

    var body: some Commands {
        CommandGroup(replacing: .sidebar) {
            Button(
                (sidebarCommands?.isLeftSidebarVisible ?? true)
                    ? "Masquer le volet latéral"
                    : "Afficher le volet latéral"
            ) {
                if let sidebarCommands {
                    sidebarCommands.toggleLeftSidebar()
                } else {
                    NotificationCenter.default.post(name: .valentineToggleLeftSidebar, object: nil)
                }
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
            .disabled(sidebarCommands?.isFocusModeEnabled ?? false)

            Button(
                (sidebarCommands?.isRightSidebarVisible ?? true)
                    ? "Masquer l'inspecteur"
                    : "Afficher l'inspecteur"
            ) {
                if let sidebarCommands {
                    sidebarCommands.toggleRightSidebar()
                } else {
                    NotificationCenter.default.post(name: .valentineToggleRightSidebar, object: nil)
                }
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(sidebarCommands?.isFocusModeEnabled ?? false)
        }
    }
}

private struct ValentineFileCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Nouveau…") {
                NotificationCenter.default.post(name: .valentineNewDocument, object: nil)
            }
            .keyboardShortcut("n", modifiers: [.command])

            Divider()

            Button("Choisir un dossier racine…") {
                ValentineWorkspaceManager.shared.chooseRootFolder()
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])

            Divider()

            Menu("Exporter") {
                Button("Exporter en HTML…") {
                    NotificationCenter.default.post(name: .valentineExportHTML, object: nil)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])

                Button("Exporter en PDF…") {
                    NotificationCenter.default.post(name: .valentineExportPDF, object: nil)
                }
                .keyboardShortcut("e", modifiers: [.command, .option])
                Button("Exporter en TXT…") {
                                    NotificationCenter.default.post(name: .valentineExportTXT, object: nil)
                                }
            }
        }
    }
}

private struct ValentinePrintCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .printItem) {
            Button("Imprimer…") {
                NotificationCenter.default.post(name: .valentinePrintDocument, object: nil)
            }
            .keyboardShortcut("p", modifiers: [.command])
        }
    }
}

private struct ValentineFindCommands: Commands {
    var body: some Commands {
        CommandGroup(after: .textEditing) {
            Menu("Rechercher") {
                Button("Rechercher…") {
                    NotificationCenter.default.post(name: .valentineShowFind, object: nil)
                }
                .keyboardShortcut("f", modifiers: [.command])

                Button("Rechercher et remplacer…") {
                    NotificationCenter.default.post(name: .valentineShowFindAndReplace, object: nil)
                }
                .keyboardShortcut("f", modifiers: [.command, .option])

                Divider()

                Button("Rechercher le suivant") {
                    NotificationCenter.default.post(name: .valentineFindNext, object: nil)
                }
                .keyboardShortcut("g", modifiers: [.command])

                Button("Rechercher le précédent") {
                    NotificationCenter.default.post(name: .valentineFindPrevious, object: nil)
                }
                .keyboardShortcut("g", modifiers: [.command, .shift])

                Divider()

                Button("Rechercher la sélection") {
                    NotificationCenter.default.post(name: .valentineUseSelectionForFind, object: nil)
                }
            }
        }
    }
}

private struct ValentineViewCommands: Commands {
    @FocusedValue(\.sidebarCommands) private var sidebarCommands
    @ObservedObject private var typography = ValentineTypographySettings.shared

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Group {
                Toggle(
                    "Aperçu du document",
                    isOn: Binding(
                        get: { sidebarCommands?.isPreviewModeEnabled ?? false },
                        set: { _ in
                            if let sidebarCommands {
                                sidebarCommands.togglePreviewMode()
                            } else {
                                NotificationCenter.default.post(name: .valentineTogglePreview, object: nil)
                            }
                        }
                    )
                )
                .keyboardShortcut("r", modifiers: [.command])
                .disabled(!(sidebarCommands?.canPreviewActiveFile ?? false))

                Toggle("Mode texte brut", isOn: $typography.isRawModeEnabled)
                    .keyboardShortcut("r", modifiers: [.command, .option])
                    .disabled(!(sidebarCommands?.canPreviewActiveFile ?? false) || (sidebarCommands?.isPreviewModeEnabled ?? false))

                Toggle(
                    "Mode Focus",
                    isOn: Binding(
                        get: { sidebarCommands?.isFocusModeEnabled ?? false },
                        set: { _ in
                            if let sidebarCommands {
                                sidebarCommands.toggleFocusMode()
                            } else {
                                NotificationCenter.default.post(name: .valentineToggleFocusMode, object: nil)
                            }
                        }
                    )
                )
                .keyboardShortcut("f", modifiers: [.command, .shift])

                Divider()

                Picker("Thème", selection: $typography.themeMode) {
                    ForEach(ValentineThemeMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                Toggle("Réduire la fatigue visuelle", isOn: $typography.isEyeComfortEnabled)
                                    .keyboardShortcut("y", modifiers: [.command, .shift])

                Toggle("Barre de balisage flottante", isOn: $typography.isFormattingBarVisible)
                    .keyboardShortcut("b", modifiers: [.command, .option])

                Toggle("Défilement machine à écrire", isOn: $typography.isTypewriterScrollingEnabled)
                    .keyboardShortcut("t", modifiers: [.command, .shift])
            }

            Group {
                Divider()

                Button("Agrandir le texte") {
                    typography.increaseFontSize()
                }
                .keyboardShortcut("+", modifiers: [.command])
                .disabled(typography.sizePreset == ValentineFontSizePreset.allCases.last)

                Button("Agrandir le texte (clavier QWERTY)") {
                    typography.increaseFontSize()
                }
                .keyboardShortcut("=", modifiers: [.command])
                .hidden()

                Button("Réduire le texte") {
                    typography.decreaseFontSize()
                }
                .keyboardShortcut("-", modifiers: [.command])
                .disabled(typography.sizePreset == ValentineFontSizePreset.allCases.first)

                Button("Taille par défaut") {
                    typography.resetFontSize()
                }
                .keyboardShortcut("0", modifiers: [.command])
                .disabled(typography.sizePreset == .m)
            }
        }
    }
}

private struct ValentineMarkupCommands: Commands {
    @FocusedValue(\.textView) private var focusedTextView

    var body: some Commands {
        CommandMenu("Balisage") {
            Group {
                Button("Gras") {
                    postOrApply(.bold, notification: .valentineFormatBold)
                }
                .keyboardShortcut("b", modifiers: [.command])

                Button("Italique") {
                    postOrApply(.italic, notification: .valentineFormatItalic)
                }
                .keyboardShortcut("i", modifiers: [.command])

                Button("Souligné") {
                    postOrApply(.underline, notification: .valentineFormatUnderline)
                }
                .keyboardShortcut("u", modifiers: [.command])

                Button("Barré") {
                    postOrApply(.strikethrough, notification: .valentineFormatStrikethrough)
                }
                .keyboardShortcut("x", modifiers: [.command, .shift])

                Button("Surligné") {
                    postOrApply(.highlight, notification: .valentineFormatHighlight)
                }
                .keyboardShortcut("h", modifiers: [.command, .shift])
            }

            Group {
                Divider()

                Button("Code inline") {
                    postOrApply(.inlineCode, notification: .valentineFormatInlineCode)
                }
                .keyboardShortcut("e", modifiers: [.command])

                Button("Bloc de code") {
                    postOrApply(.codeBlock, notification: .valentineFormatCodeBlock)
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])

                Menu("Titre") {
                    ForEach(1...6, id: \.self) { level in
                        Button("Titre \(level)") {
                            if let textView = targetTextView() {
                                MarkdownFormatter.apply(.heading(level: level), to: textView)
                            } else {
                                NotificationCenter.default.post(
                                    name: .valentineFormatHeading,
                                    object: level
                                )
                            }
                        }
                    }
                }
            }

            Group {
                Divider()

                Button("Citation") {
                    postOrApply(.blockquote, notification: .valentineFormatBlockquote)
                }
                .keyboardShortcut("'", modifiers: [.command])

                Button("Liste à puces") {
                    postOrApply(.bulletList, notification: .valentineFormatBulletList)
                }

                Button("Liste numérotée") {
                    postOrApply(.numberedList, notification: .valentineFormatNumberedList)
                }

                Button("Liste de tâches") {
                    postOrApply(.taskList, notification: .valentineFormatTaskList)
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])
            }

            Group {
                Divider()

                Button("Lien") {
                    postOrApply(.link, notification: .valentineFormatLink)
                }
                .keyboardShortcut("k", modifiers: [.command])

                Button("Image…") {
                    if let textView = targetTextView() as? ValentineTextView {
                        textView.presentImagePickerPanel()
                    } else {
                        NotificationCenter.default.post(name: .valentineInsertImage, object: nil)
                    }
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])

                Button("Séparateur") {
                    postOrApply(.horizontalRule, notification: .valentineFormatHorizontalRule)
                }

                Button("Tableau") {
                    postOrApply(.table, notification: .valentineFormatTable)
                }
                .keyboardShortcut("t", modifiers: [.command, .option])

                Button("Note de bas de page") {
                    postOrApply(.footnote, notification: .valentineFormatFootnote)
                }

                Divider()

                Button("Commentaire") {
                    postOrApply(.comment, notification: .valentineFormatComment)
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            }
        }
    }

    private func targetTextView() -> NSTextView? {
        if let focusedTextView {
            return focusedTextView
        }
        return NSApp.keyWindow?.firstResponder as? NSTextView
    }

    private func postOrApply(_ action: MarkdownFormattingAction, notification: Notification.Name) {
        if let textView = targetTextView() {
            MarkdownFormatter.apply(action, to: textView)
        } else {
            NotificationCenter.default.post(name: notification, object: nil)
        }
    }
}

private struct ValentineTitlebarHitInterceptor: NSViewRepresentable {
    let isEnabled: Bool
    let onHoverChanged: (Bool) -> Void
    let onClick: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(isEnabled: isEnabled, onHoverChanged: onHoverChanged, onClick: onClick)
    }

    func makeNSView(context: Context) -> TrackingNSView {
        let view = TrackingNSView()
        view.onHoverChanged = { hovering in
            context.coordinator.onHoverChanged(hovering)
        }
        context.coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ nsView: TrackingNSView, context: Context) {
        context.coordinator.isEnabled = isEnabled
        context.coordinator.onHoverChanged = onHoverChanged
        context.coordinator.onClick = onClick
        nsView.onHoverChanged = { hovering in
            context.coordinator.onHoverChanged(hovering)
        }
    }

    final class TrackingNSView: NSView {
        var onHoverChanged: ((Bool) -> Void)?
        private var trackingArea: NSTrackingArea?

        override var mouseDownCanMoveWindow: Bool { false }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea {
                removeTrackingArea(trackingArea)
            }
            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseEntered(with event: NSEvent) {
            onHoverChanged?(true)
        }

        override func mouseExited(with event: NSEvent) {
            onHoverChanged?(false)
        }
    }

    final class Coordinator {
        var isEnabled: Bool
        var onHoverChanged: (Bool) -> Void
        var onClick: () -> Void
        private var monitor: Any?
        private weak var targetView: NSView?

        init(isEnabled: Bool, onHoverChanged: @escaping (Bool) -> Void, onClick: @escaping () -> Void) {
            self.isEnabled = isEnabled
            self.onHoverChanged = onHoverChanged
            self.onClick = onClick
        }

        deinit {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
        }

        func attach(to view: NSView) {
            targetView = view
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                guard let self,
                      self.isEnabled,
                      let view = self.targetView,
                      let window = view.window,
                      event.window === window,
                      window.attachedSheet == nil,
                      !view.isHiddenOrHasHiddenAncestor else {
                    return event
                }

                let rectInWindow = view.convert(view.bounds, to: nil)
                if rectInWindow.contains(event.locationInWindow) {
                    DispatchQueue.main.async {
                        self.onClick()
                    }
                    return nil
                }
                return event
            }
        }
    }
}
