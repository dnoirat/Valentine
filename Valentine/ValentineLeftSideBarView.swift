import SwiftUI

struct ValentineLeftSidebarView: View {
    private struct PendingCreation: Equatable {
        let parentDirectory: URL
        let isDirectory: Bool
    }

    @ObservedObject private var workspace = ValentineWorkspaceManager.shared
    let activeFileURL: URL?
    let onSelectFile: (URL) -> Void
    let onItemRenamed: (URL, URL) -> Void
    let onItemDeleted: (URL) -> Void

    @State private var expandedFolderIDs: Set<URL> = []
    @State private var selectedFolderURL: URL?
    @State private var lastItemSelectDate: Date = .distantPast
    @State private var renamingNodeURL: URL?
    @State private var renameDraft: String = ""
    @State private var pendingCreation: PendingCreation?
    @State private var creationDraft: String = ""
    @State private var itemPendingDeletion: ValentineFileNode?

    static var accentColor: Color {
            ValentinePalette.olivettiRed
        }

        private var themeAccentColor: Color {
            ValentinePalette.olivettiRed
        }

    private var activeCreationDirectory: URL? {
        guard let rootURL = workspace.rootFolderURL else { return nil }
        let rootPath = rootURL.standardizedFileURL.path

        if let selectedFolderURL {
            let folderPath = selectedFolderURL.standardizedFileURL.path
            if folderPath == rootPath || folderPath.hasPrefix(rootPath + "/") {
                return selectedFolderURL
            }
        }

        if let activeFileURL {
            let parentURL = activeFileURL.deletingLastPathComponent().standardizedFileURL
            let parentPath = parentURL.path
            if parentPath == rootPath || parentPath.hasPrefix(rootPath + "/") {
                return parentURL
            }
        }

        return rootURL
    }

    private var exportableActiveFileURL: URL? {
        guard let url = activeFileURL,
              !ValentineImageStore.isSupportedImageURL(url),
              !ValentineWorkspaceManager.isExportedDocumentURL(url) else {
            return nil
        }
        return url
    }

    var body: some View {
        Group {
            if let rootURL = workspace.rootFolderURL {
                folderContentView(rootURL: rootURL)
            } else {
                emptyStateView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ValentinePalette.NativeSidebarBackground().ignoresSafeArea())
        .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 340)
        .onChange(of: workspace.rootFolderURL) { _, _ in
            expandedFolderIDs.removeAll()
            selectedFolderURL = nil
            renamingNodeURL = nil
            pendingCreation = nil
        }
        .alert(
            itemPendingDeletion?.isDirectory == true ? "Supprimer le dossier ?" : "Supprimer le fichier ?",
            isPresented: Binding(
                get: { itemPendingDeletion != nil },
                set: { if !$0 { itemPendingDeletion = nil } }
            ),
            presenting: itemPendingDeletion
        ) { node in
            Button("Placer dans la corbeille", role: .destructive) {
                confirmDelete(node)
            }
            Button("Annuler", role: .cancel) {
                itemPendingDeletion = nil
            }
        } message: { node in
            if node.isDirectory {
                Text("Le dossier « \(node.name) » et tout son contenu seront déplacés dans la corbeille.")
            } else {
                Text("Le fichier « \(node.name) » sera déplacé dans la corbeille.")
            }
        }
    }

    private var emptyStateView: some View {
        VStack {
            Spacer()
            Button {
                workspace.chooseRootFolder()
            } label: {
                Label("Choisir un dossier racine", systemImage: "folder.badge.plus")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(themeAccentColor)
            .controlSize(.regular)
            Spacer()
        }
        .padding(.horizontal, 16)
    }

    private func folderContentView(rootURL: URL) -> some View {
        let isCreatingAtRoot = pendingCreation?.parentDirectory.standardizedFileURL == rootURL.standardizedFileURL

        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text(rootURL.lastPathComponent.uppercased())
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 4)

                    Menu {
                        Button {
                            startInlineCreation(isDirectory: false)
                        } label: {
                            Label("Nouveau fichier", systemImage: "doc.badge.plus")
                        }

                        Button {
                            startInlineCreation(isDirectory: true)
                        } label: {
                            Label("Nouveau dossier", systemImage: "folder.badge.plus")
                        }

                        Divider()

                        Button {
                            workspace.isImgFolderHidden.toggle()
                        } label: {
                            Label(
                                workspace.isImgFolderHidden
                                    ? "Afficher le dossier img"
                                    : "Masquer le dossier img",
                                systemImage: workspace.isImgFolderHidden ? "eye" : "eye.slash"
                            )
                        }

                        Button {
                            workspace.showFileExtensions.toggle()
                        } label: {
                            Label(
                                workspace.showFileExtensions
                                    ? "Masquer les extensions de fichiers"
                                    : "Afficher les extensions de fichiers",
                                systemImage: workspace.showFileExtensions ? "eye.slash" : "eye"
                            )
                        }

                        Menu {
                                                    Picker("Trier par", selection: $workspace.sortOrder) {
                                                        ForEach(ValentineWorkspaceSortOrder.allCases) { order in
                                                            Text(order.title).tag(order)
                                                        }
                                                    }
                                                    .pickerStyle(.inline)
                                                    .labelsHidden()

                                                    Divider()

                                                    Toggle("Dossiers en haut", isOn: $workspace.showFoldersFirst)
                                                } label: {
                                                    Label("Trier par", systemImage: "arrow.up.arrow.down")
                                                }

                        Divider()

                        Menu {
                            Button {
                                if let fileURL = exportableActiveFileURL {
                                    ValentineDocumentExporter.shared.exportFile(at: fileURL, format: .html)
                                }
                            } label: {
                                Label("HTML…", systemImage: "doc.richtext")
                            }

                            Button {
                                if let fileURL = exportableActiveFileURL {
                                    ValentineDocumentExporter.shared.exportFile(at: fileURL, format: .pdf)
                                }
                            } label: {
                                Label("PDF…", systemImage: "doc.fill")
                            }
                            Button {
                                if let fileURL = exportableActiveFileURL {
                                        ValentineDocumentExporter.shared.exportFile(at: fileURL, format: .txt)
                                }
                            } label: {
                                Label("TXT…", systemImage: "doc.plaintext")
                            }
                        } label: {
                            Label("Exporter", systemImage: "square.and.arrow.up")
                        }
                        .disabled(exportableActiveFileURL == nil)

                        Divider()

                        Button {
                            workspace.chooseRootFolder()
                        } label: {
                            Label("Choisir un dossier racine…", systemImage: "folder")
                        }
                    } label: {
                                            Image(systemName: "ellipsis")
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(themeAccentColor)
                                                .frame(width: 22, height: 18)
                                                .contentShape(Rectangle())
                                        }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Options du dossier")
                }

                if workspace.items.isEmpty && pendingCreation == nil {
                    VStack(spacing: 6) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 18, weight: .light))
                            .foregroundStyle(.tertiary)

                        Text("Aucun fichier compatible")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)

                        Text("Formats pris en charge : .md, .markdown, .txt, .html, .pdf, .jpg et .png")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .padding(.horizontal, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                    )
                } else {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if isCreatingAtRoot, let creation = pendingCreation {
                            ValentineInlineCreationRow(
                                isDirectory: creation.isDirectory,
                                depth: 0,
                                draft: $creationDraft,
                                onCommit: commitInlineCreation,
                                onCancel: cancelInlineCreation
                            )
                        }

                        ForEach(workspace.items) { node in
                            ValentineFileBranchView(
                                node: node,
                                depth: 0,
                                activeFileURL: activeFileURL,
                                selectedFolderURL: selectedFolderURL,
                                renamingNodeURL: renamingNodeURL,
                                renameDraft: $renameDraft,
                                pendingCreationParentURL: pendingCreation?.parentDirectory,
                                pendingCreationIsDirectory: pendingCreation?.isDirectory ?? false,
                                creationDraft: $creationDraft,
                                expandedFolderIDs: $expandedFolderIDs,
                                onTapItem: handleItemTap(_:),
                                onRequestRename: startRenaming(_:),
                                onCommitRename: commitRename(for:),
                                onCancelRename: cancelRename,
                                onCommitCreation: commitInlineCreation,
                                onCancelCreation: cancelInlineCreation,
                                onRequestDelete: { itemPendingDeletion = $0 }
                            )
                        }
                    }
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
    }

    // MARK: - Création inline

    private func startInlineCreation(isDirectory: Bool) {
        guard let targetDir = activeCreationDirectory else { return }
        renamingNodeURL = nil
        expandFolderHierarchy(for: targetDir)
        creationDraft = ""
        pendingCreation = PendingCreation(parentDirectory: targetDir, isDirectory: isDirectory)
    }

    private func commitInlineCreation() {
        guard let creation = pendingCreation else { return }
        let trimmed = creationDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        pendingCreation = nil
        creationDraft = ""

        guard !trimmed.isEmpty else { return }

        if creation.isDirectory {
            if let createdURL = workspace.createNewFolder(named: trimmed, in: creation.parentDirectory) {
                expandFolderHierarchy(for: creation.parentDirectory)
                selectedFolderURL = createdURL
                lastItemSelectDate = Date()
            }
        } else {
            if let createdURL = workspace.createNewFile(named: trimmed, in: creation.parentDirectory) {
                expandFolderHierarchy(for: creation.parentDirectory)
                selectedFolderURL = nil
                lastItemSelectDate = Date()
                onSelectFile(createdURL)
            }
        }
    }

    private func expandFolderHierarchy(for directoryURL: URL) {
        guard let rootURL = workspace.rootFolderURL else { return }
        let rootPath = rootURL.standardizedFileURL.path
        var current = directoryURL.standardizedFileURL

        while current.path.hasPrefix(rootPath) && current.path != rootPath {
            expandedFolderIDs.insert(current)
            current = current.deletingLastPathComponent().standardizedFileURL
        }
    }

    private func cancelInlineCreation() {
        pendingCreation = nil
        creationDraft = ""
    }

    // MARK: - Actions clic, renommage & suppression

    private func handleItemTap(_ node: ValentineFileNode) {
        pendingCreation = nil
        let now = Date()

        if node.isDirectory {
            if selectedFolderURL?.standardizedFileURL == node.url.standardizedFileURL {
                if now.timeIntervalSince(lastItemSelectDate) >= 0.35 {
                    startRenaming(node)
                }
            } else {
                renamingNodeURL = nil
                selectedFolderURL = node.url
                lastItemSelectDate = now
            }
        } else {
            let isAlreadyActive = activeFileURL?.standardizedFileURL == node.url.standardizedFileURL
                && selectedFolderURL == nil

            if isAlreadyActive {
                if now.timeIntervalSince(lastItemSelectDate) >= 0.35 {
                    startRenaming(node)
                }
            } else {
                renamingNodeURL = nil
                selectedFolderURL = nil
                lastItemSelectDate = now
                onSelectFile(node.url)
            }
        }
    }

    private func startRenaming(_ node: ValentineFileNode) {
        pendingCreation = nil
        if node.isDirectory {
            selectedFolderURL = node.url
        } else {
            selectedFolderURL = nil
        }
        renameDraft = node.displayName
        renamingNodeURL = node.url
    }

    private func commitRename(for node: ValentineFileNode) {
        guard renamingNodeURL?.standardizedFileURL == node.url.standardizedFileURL else { return }
        let draft = renameDraft
        renamingNodeURL = nil

        guard let newURL = workspace.renameItem(at: node.url, to: draft) else { return }

        if node.isDirectory {
            let oldStandardized = node.url.standardizedFileURL
            let newStandardized = newURL.standardizedFileURL
            if expandedFolderIDs.remove(oldStandardized) != nil || expandedFolderIDs.remove(node.url) != nil {
                expandedFolderIDs.insert(newStandardized)
            }
            if selectedFolderURL?.standardizedFileURL == oldStandardized {
                selectedFolderURL = newURL
            }
        }

        if newURL.standardizedFileURL != node.url.standardizedFileURL {
            onItemRenamed(node.url, newURL)
        }
    }

    private func cancelRename() {
        renamingNodeURL = nil
    }

    private func confirmDelete(_ node: ValentineFileNode) {
        itemPendingDeletion = nil
        if renamingNodeURL?.standardizedFileURL == node.url.standardizedFileURL {
            renamingNodeURL = nil
        }
        if selectedFolderURL?.standardizedFileURL == node.url.standardizedFileURL {
            selectedFolderURL = nil
        }
        expandedFolderIDs.remove(node.url)
        expandedFolderIDs.remove(node.url.standardizedFileURL)

        if workspace.deleteItem(at: node.url) {
            onItemDeleted(node.url)
        }
    }
}

// MARK: - Ligne de création inline

private struct ValentineInlineCreationRow: View {
    let isDirectory: Bool
    let depth: Int
    @Binding var draft: String
    let onCommit: () -> Void
    let onCancel: () -> Void

    @FocusState private var isFieldFocused: Bool

    private var rowAccentColor: Color {
        ValentinePalette.olivettiRed
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: isDirectory ? "folder" : "doc.text")
                .font(.system(size: 11))
                .foregroundStyle(rowAccentColor)
                .frame(width: 14)

            TextField(isDirectory ? "Nom du dossier" : "Nom du fichier", text: $draft)
                .font(.system(size: 12))
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .valentineTextFieldChrome(
                    .inline,
                    isFocused: isFieldFocused,
                    accentColor: rowAccentColor
                )
                .focused($isFieldFocused)
                .onSubmit {
                    onCommit()
                }
                .onExitCommand {
                    onCancel()
                }
                .onAppear {
                    DispatchQueue.main.async {
                        isFieldFocused = true
                    }
                }
                .onChange(of: isFieldFocused) { wasFocused, isNowFocused in
                    if wasFocused && !isNowFocused {
                        onCommit()
                    }
                }
        }
        .padding(.leading, CGFloat(depth) * 12 + 4)
        .padding(.trailing, 8)
        .padding(.vertical, 4)
    }
}

// MARK: - Branche et ligne de fichier

private struct ValentineFileBranchView: View {
    let node: ValentineFileNode
    let depth: Int
    let activeFileURL: URL?
    let selectedFolderURL: URL?
    let renamingNodeURL: URL?
    @Binding var renameDraft: String
    let pendingCreationParentURL: URL?
    let pendingCreationIsDirectory: Bool
    @Binding var creationDraft: String
    @Binding var expandedFolderIDs: Set<URL>
    let onTapItem: (ValentineFileNode) -> Void
    let onRequestRename: (ValentineFileNode) -> Void
    let onCommitRename: (ValentineFileNode) -> Void
    let onCancelRename: () -> Void
    let onCommitCreation: () -> Void
    let onCancelCreation: () -> Void
    let onRequestDelete: (ValentineFileNode) -> Void

    private var folderKey: URL {
        node.id.standardizedFileURL
    }

    private var isExpanded: Bool {
        expandedFolderIDs.contains(folderKey) || expandedFolderIDs.contains(node.id)
    }

    private var isActive: Bool {
        if node.isDirectory {
            return selectedFolderURL?.standardizedFileURL == node.url.standardizedFileURL
        }
        return activeFileURL?.standardizedFileURL == node.url.standardizedFileURL
    }

    private var isRenaming: Bool {
        renamingNodeURL?.standardizedFileURL == node.url.standardizedFileURL
    }

    private var isCreatingInsideThisFolder: Bool {
        node.isDirectory && pendingCreationParentURL?.standardizedFileURL == node.url.standardizedFileURL
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ValentineFileRowView(
                node: node,
                depth: depth,
                isExpanded: isExpanded,
                isActive: isActive,
                isRenaming: isRenaming,
                renameDraft: $renameDraft,
                onToggleExpand: toggleFolderExpand,
                onTapLabel: { onTapItem(node) },
                onRequestRename: { onRequestRename(node) },
                onCommitRename: { onCommitRename(node) },
                onCancelRename: onCancelRename,
                onRequestDelete: { onRequestDelete(node) }
            )

            if node.isDirectory && isExpanded {
                if isCreatingInsideThisFolder {
                    ValentineInlineCreationRow(
                        isDirectory: pendingCreationIsDirectory,
                        depth: depth + 1,
                        draft: $creationDraft,
                        onCommit: onCommitCreation,
                        onCancel: onCancelCreation
                    )
                }

                if let children = node.children {
                    ForEach(children) { child in
                        ValentineFileBranchView(
                            node: child,
                            depth: depth + 1,
                            activeFileURL: activeFileURL,
                            selectedFolderURL: selectedFolderURL,
                            renamingNodeURL: renamingNodeURL,
                            renameDraft: $renameDraft,
                            pendingCreationParentURL: pendingCreationParentURL,
                            pendingCreationIsDirectory: pendingCreationIsDirectory,
                            creationDraft: $creationDraft,
                            expandedFolderIDs: $expandedFolderIDs,
                            onTapItem: onTapItem,
                            onRequestRename: onRequestRename,
                            onCommitRename: onCommitRename,
                            onCancelRename: onCancelRename,
                            onCommitCreation: onCommitCreation,
                            onCancelCreation: onCancelCreation,
                            onRequestDelete: onRequestDelete
                        )
                    }
                }
            }
        }
    }

    private func toggleFolderExpand() {
        withAnimation(.easeInOut(duration: 0.14)) {
            if isExpanded {
                expandedFolderIDs.remove(folderKey)
                expandedFolderIDs.remove(node.id)
            } else {
                expandedFolderIDs.insert(folderKey)
            }
        }
    }
}

private struct ValentineFileRowView: View {
    @ObservedObject private var workspace = ValentineWorkspaceManager.shared
    let node: ValentineFileNode
    let depth: Int
    let isExpanded: Bool
    let isActive: Bool
    let isRenaming: Bool
    @Binding var renameDraft: String
    let onToggleExpand: () -> Void
    let onTapLabel: () -> Void
    let onRequestRename: () -> Void
    let onCommitRename: () -> Void
    let onCancelRename: () -> Void
    let onRequestDelete: () -> Void

    @State private var isHovering = false
    @FocusState private var isRenameFieldFocused: Bool

    private var isExportedDocument: Bool {
        ValentineWorkspaceManager.isExportedDocumentURL(node.url)
    }

    private var fileIconName: String {
            if ValentineImageStore.isSupportedImageURL(node.url) {
                return "photo"
            }
            if ValentineWorkspaceManager.isPDFFileURL(node.url) {
                return "doc.fill"
            }
            if ValentineWorkspaceManager.isHTMLFileURL(node.url) {
                return "doc.richtext"
            }
            if node.url.pathExtension.lowercased() == "txt" {
                return "doc.plaintext"
            }
            return "doc.text"
        }

    private var rowAccentColor: Color {
        ValentinePalette.olivettiRed
    }

    private var rowLabelColor: Color {
            if isActive && !node.isDirectory {
                return .primary
            }
            if !node.isDirectory && isExportedDocument {
                return .secondary
            }
            return .primary
        }

    var body: some View {
        HStack(spacing: 6) {
            if node.isDirectory {
                Button(action: onToggleExpand) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 10, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Image(systemName: isExpanded ? "folder.fill" : "folder")
                    .font(.system(size: 11))
                    .foregroundStyle(isActive ? rowAccentColor : .secondary)
                    .frame(width: 14)
            } else {
                Spacer()
                    .frame(width: 10)

                Image(systemName: fileIconName)
                    .font(.system(size: 11))
                    .foregroundStyle(isActive ? rowAccentColor : .secondary)
                    .frame(width: 14)
            }

            if isRenaming {
                            TextField("", text: $renameDraft)
                                .font(.system(size: 12))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .valentineTextFieldChrome(
                                    .inline,
                                    isFocused: isRenameFieldFocused,
                                    accentColor: rowAccentColor
                                )
                                .focused($isRenameFieldFocused)
                                .onSubmit {
                                    onCommitRename()
                                }
                                .onExitCommand {
                                    onCancelRename()
                                }
                                .onAppear {
                                    DispatchQueue.main.async {
                                        isRenameFieldFocused = true
                                    }
                                }
                                .onChange(of: isRenameFieldFocused) { wasFocused, isNowFocused in
                                    if wasFocused && !isNowFocused && isRenaming {
                                        onCommitRename()
                                    }
                                }
                        
            } else {
                Button(action: onTapLabel) {
                    HStack(spacing: 0) {
                        Text(workspace.showFileExtensions ? node.name : node.displayName)
                            .font(.system(size: 12, weight: isActive && !node.isDirectory ? .semibold : .regular))
                            .foregroundStyle(rowLabelColor)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, CGFloat(depth) * 12 + 4)
        .padding(.trailing, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(backgroundColor)
        )
        .onHover { hovering in
            isHovering = hovering
        }
        .contextMenu {
            if !node.isDirectory
                && !ValentineImageStore.isSupportedImageURL(node.url)
                && !ValentineWorkspaceManager.isExportedDocumentURL(node.url) {
                Menu {
                    Button {
                        ValentineDocumentExporter.shared.exportFile(at: node.url, format: .html)
                    } label: {
                        Label("HTML…", systemImage: "doc.richtext")
                    }

                    Button {
                        ValentineDocumentExporter.shared.exportFile(at: node.url, format: .pdf)
                    } label: {
                        Label("PDF…", systemImage: "doc.fill")
                    }

                    Button {
                        ValentineDocumentExporter.shared.exportFile(at: node.url, format: .txt)
                    } label: {
                        Label("TXT…", systemImage: "doc.plaintext")
                    }
                } label: {
                    Label("Exporter", systemImage: "square.and.arrow.up")
                }

                Divider()
            }

            Button {
                onRequestRename()
            } label: {
                Label("Renommer", systemImage: "pencil")
            }

            Divider()

            Button(role: .destructive) {
                onRequestDelete()
            } label: {
                Label("Placer dans la corbeille", systemImage: "trash")
            }
        }
    }

    private var backgroundColor: Color {
            if isActive {
                return node.isDirectory
                    ? Color.primary.opacity(0.14)
                    : rowAccentColor.opacity(0.38)
            }
            if isHovering {
                return Color.primary.opacity(0.06)
            }
            return Color.clear
        }
}
