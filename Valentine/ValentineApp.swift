import SwiftUI
import AppKit

extension Notification.Name {
    static let valentineFormatBold = Notification.Name("valentineFormatBold")
    static let valentineFormatItalic = Notification.Name("valentineFormatItalic")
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
    static let valentineToggleRightSidebar = Notification.Name("valentineToggleRightSidebar")
    static let valentineNavigateToRange = Notification.Name("valentineNavigateToRange")
    static let valentineEditorSelectionDidChange = Notification.Name("valentineEditorSelectionDidChange")
}

struct ValentineDocumentContainerView: View {
    @Binding var text: String
    let fileURL: URL?
    @State private var isModified: Bool
    @State private var columnVisibility: NavigationSplitViewVisibility = .detailOnly
    @State private var isRightSidebarPresented: Bool = false
    @State private var selectedSidebarFileURL: URL?
    @State private var sidebarText: String = ""
    @State private var sidebarSaveWorkItem: DispatchWorkItem?
    @ObservedObject private var typography = ValentineTypographySettings.shared
    @Environment(\.openSettings) private var openSettings

    init(text: Binding<String>, fileURL: URL?) {
        self._text = text
        self.fileURL = fileURL
        self._isModified = State(initialValue: fileURL == nil)
    }

    private var activeFileURL: URL? {
        selectedSidebarFileURL ?? fileURL
    }

    private var activeTextBinding: Binding<String> {
        Binding(
            get: {
                selectedSidebarFileURL != nil ? sidebarText : text
            },
            set: { newValue in
                if selectedSidebarFileURL != nil {
                    sidebarText = newValue
                    scheduleSidebarFileSave()
                } else {
                    text = newValue
                }
            }
        )
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            ValentineLeftSidebarView(
                activeFileURL: activeFileURL,
                onSelectFile: loadFileFromSidebar(_:),
                onItemRenamed: handleSidebarItemRenamed(from:to:),
                onItemDeleted: handleSidebarItemDeleted(at:)
            )
        } detail: {
            ValentineEditorView(
                text: activeTextBinding,
                isModified: $isModified,
                fileURL: activeFileURL
            )
            .ignoresSafeArea(.container, edges: .top)
            .scrollEdgeEffectStyle(.soft, for: .top)
        }
        .navigationTitle(selectedSidebarFileURL?.lastPathComponent ?? fileURL?.lastPathComponent ?? "Sans titre")
        .inspector(isPresented: $isRightSidebarPresented) {
            ValentineRightSidebarView(text: activeTextBinding.wrappedValue)
        }
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                Button {
                    openSettings()
                } label: {
                    Image(systemName: "gearshape")
                }
                .help("Réglages")

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isRightSidebarPresented.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.right")
                }
                .help(isRightSidebarPresented ? "Masquer le volet latéral" : "Afficher le volet latéral")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .valentineToggleRightSidebar)) { _ in
            withAnimation(.easeInOut(duration: 0.18)) {
                isRightSidebarPresented.toggle()
            }
        }
        .onDisappear {
            flushSidebarFileSave()
        }
        .preferredColorScheme(typography.backgroundPreset.colorScheme)
    }

    private func loadFileFromSidebar(_ url: URL) {
        if selectedSidebarFileURL?.standardizedFileURL == url.standardizedFileURL {
            return
        }

        flushSidebarFileSave()

        guard let content = try? String(contentsOf: url, encoding: .utf8) else {
            return
        }

        selectedSidebarFileURL = url
        sidebarText = content
        isModified = false
    }

    private func scheduleSidebarFileSave() {
        guard selectedSidebarFileURL != nil else { return }
        sidebarSaveWorkItem?.cancel()
        let workItem = DispatchWorkItem {
            flushSidebarFileSave()
        }
        sidebarSaveWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: workItem)
    }

    private func flushSidebarFileSave() {
        sidebarSaveWorkItem?.cancel()
        sidebarSaveWorkItem = nil
        guard let url = selectedSidebarFileURL else { return }
        try? sidebarText.write(to: url, atomically: true, encoding: .utf8)
        isModified = false
    }

    private func handleSidebarItemRenamed(from oldURL: URL, to newURL: URL) {
        guard let currentURL = selectedSidebarFileURL else { return }
        let currentPath = currentURL.standardizedFileURL.path
        let oldPath = oldURL.standardizedFileURL.path

        if currentPath == oldPath {
            selectedSidebarFileURL = newURL
        } else if currentPath.hasPrefix(oldPath + "/") {
            let relativePath = String(currentPath.dropFirst(oldPath.count + 1))
            selectedSidebarFileURL = newURL.appendingPathComponent(relativePath)
        }
    }

    private func handleSidebarItemDeleted(at deletedURL: URL) {
        guard let currentURL = selectedSidebarFileURL else { return }
        let currentPath = currentURL.standardizedFileURL.path
        let deletedPath = deletedURL.standardizedFileURL.path

        if currentPath == deletedPath || currentPath.hasPrefix(deletedPath + "/") {
            sidebarSaveWorkItem?.cancel()
            sidebarSaveWorkItem = nil
            selectedSidebarFileURL = nil
            sidebarText = ""
            isModified = (fileURL == nil)
        }
    }
}

@main
struct ValentineApp: App {
    @FocusedValue(\.textView) private var focusedTextView
    @ObservedObject private var typography = ValentineTypographySettings.shared

    var body: some Scene {
        DocumentGroup(newDocument: ValentineDocument()) { configuration in
            ValentineDocumentContainerView(
                text: configuration.$document.text,
                fileURL: configuration.fileURL
            )
        }
        .commands {
            CommandGroup(replacing: .newItem) {}

            CommandGroup(after: .sidebar) {
                Button("Afficher / Masquer le volet latéral") {
                    NotificationCenter.default.post(name: .valentineToggleRightSidebar, object: nil)
                }
                .keyboardShortcut("i", modifiers: [.command, .option])

                Divider()
            }

            CommandGroup(after: .toolbar) {
                Divider()

                Toggle("Défilement machine à écrire", isOn: $typography.isTypewriterScrollingEnabled)
                    .keyboardShortcut("t", modifiers: [.command, .shift])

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

            CommandMenu("Balisage") {
                Button("Gras") {
                    postOrApply(.bold, notification: .valentineFormatBold)
                }
                .keyboardShortcut("b", modifiers: [.command])

                Button("Italique") {
                    postOrApply(.italic, notification: .valentineFormatItalic)
                }
                .keyboardShortcut("i", modifiers: [.command])

                Button("Biffé") {
                    postOrApply(.strikethrough, notification: .valentineFormatStrikethrough)
                }
                .keyboardShortcut("x", modifiers: [.command, .shift])

                Button("Surlignage") {
                    postOrApply(.highlight, notification: .valentineFormatHighlight)
                }
                .keyboardShortcut("h", modifiers: [.command, .shift])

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

                Divider()

                Button("Lien") {
                    postOrApply(.link, notification: .valentineFormatLink)
                }
                .keyboardShortcut("k", modifiers: [.command])

                Button("Règle horizontale") {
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

        Settings {
            ValentineSettingsView()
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
