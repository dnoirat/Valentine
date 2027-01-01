import SwiftUI
import AppKit
import Combine

enum ValentineWorkspaceSortOrder: String, CaseIterable, Identifiable {
    case name
    case creationDate
    case modificationDate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name:             return "Nom"
        case .creationDate:     return "Date de création"
        case .modificationDate: return "Date de modification"
        }
    }
}

struct ValentineFileNode: Identifiable, Hashable {
    let id: URL
    let url: URL
    let name: String
    let isDirectory: Bool
    let creationDate: Date
    let modificationDate: Date
    var children: [ValentineFileNode]?

    var displayName: String {
        isDirectory ? name : url.deletingPathExtension().lastPathComponent
    }
}

final class ValentineWorkspaceManager: ObservableObject {
    static let shared = ValentineWorkspaceManager()

    @Published private(set) var rootFolderURL: URL?
    @Published private(set) var items: [ValentineFileNode] = []

    @Published var isImgFolderHidden: Bool {
        didSet {
            UserDefaults.standard.set(isImgFolderHidden, forKey: imgFolderHiddenKey)
            refresh()
        }
    }

    @Published var showFileExtensions: Bool {
        didSet {
            UserDefaults.standard.set(showFileExtensions, forKey: showFileExtensionsKey)
        }
    }

    @Published var sortOrder: ValentineWorkspaceSortOrder {
        didSet {
            UserDefaults.standard.set(sortOrder.rawValue, forKey: sortOrderKey)
            refresh()
        }
    }

    @Published var showFoldersFirst: Bool {
        didSet {
            UserDefaults.standard.set(showFoldersFirst, forKey: showFoldersFirstKey)
            refresh()
        }
    }

    private let bookmarkKey = "valentine.workspace.rootFolderBookmark"
    private let imgFolderHiddenKey = "valentine.workspace.isImgFolderHidden"
    private let showFileExtensionsKey = "valentine.workspace.showFileExtensions"
    private let sortOrderKey = "valentine.workspace.sortOrder"
    private let showFoldersFirstKey = "valentine.workspace.showFoldersFirst"

    private let textExtensions: Set<String> = ["md", "markdown", "txt"]
    private static let exportedExtensions: Set<String> = ["html", "htm", "pdf"]
    private static let scanResourceKeys: [URLResourceKey] = [.isDirectoryKey, .creationDateKey, .contentModificationDateKey]
    private static let scanResourceKeySet = Set(scanResourceKeys)

    private let autoRefreshInterval: TimeInterval = 3.0
    private var isAccessingSecurityScope = false
    private var refreshTimer: Timer?
    private var lifecycleObservers: [NSObjectProtocol] = []

    static func isHTMLExtension(_ ext: String) -> Bool {
        let lower = ext.lowercased()
        return lower == "html" || lower == "htm"
    }

    static func isPDFExtension(_ ext: String) -> Bool {
        ext.lowercased() == "pdf"
    }

    static func isHTMLFileURL(_ url: URL) -> Bool {
        isHTMLExtension(url.pathExtension)
    }

    static func isPDFFileURL(_ url: URL) -> Bool {
        isPDFExtension(url.pathExtension)
    }

    static func isExportedDocumentURL(_ url: URL) -> Bool {
        exportedExtensions.contains(url.pathExtension.lowercased())
    }

    private var allSupportedExtensions: Set<String> {
        textExtensions
            .union(Self.exportedExtensions)
            .union(ValentineImageStore.supportedExtensions)
    }

    private init() {
        let defaults = UserDefaults.standard
        self.isImgFolderHidden = defaults.object(forKey: imgFolderHiddenKey) != nil
            ? defaults.bool(forKey: imgFolderHiddenKey)
            : true

        self.showFileExtensions = defaults.bool(forKey: showFileExtensionsKey)

        self.showFoldersFirst = defaults.object(forKey: showFoldersFirstKey) != nil
            ? defaults.bool(forKey: showFoldersFirstKey)
            : true

        if let rawSort = defaults.string(forKey: sortOrderKey),
           let savedSort = ValentineWorkspaceSortOrder(rawValue: rawSort) {
            self.sortOrder = savedSort
        } else {
            self.sortOrder = .name
        }

        restoreRootFolder()
        observeAppLifecycle()
    }

    deinit {
        stopAutoRefreshTimer()
        for observer in lifecycleObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        stopAccessingCurrentRoot()
    }

    func chooseRootFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choisir un dossier racine"
        panel.prompt = "Choisir"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        if panel.runModal() == .OK, let selectedURL = panel.url {
            setRootFolder(selectedURL)
        }
    }

    func refresh() {
        guard let rootFolderURL else {
            if !items.isEmpty {
                items = []
            }
            return
        }

        let targetRoot = rootFolderURL
        let hideImg = isImgFolderHidden
        let currentSort = sortOrder
        let foldersFirst = showFoldersFirst

        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let scanned = self.scanDirectory(
                at: targetRoot,
                hideImgFolder: hideImg,
                sortOrder: currentSort,
                foldersFirst: foldersFirst
            )
            DispatchQueue.main.async {
                guard self.rootFolderURL?.standardizedFileURL == targetRoot.standardizedFileURL else { return }
                if self.items != scanned {
                    self.items = scanned
                }
            }
        }
    }

    private func sanitizeName(_ rawName: String) -> String {
        rawName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
    }

    private func observeAppLifecycle() {
        let center = NotificationCenter.default
        let becomeActive = center.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refresh()
            self?.startAutoRefreshTimerIfNeeded()
        }

        let resignActive = center.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.stopAutoRefreshTimer()
        }

        lifecycleObservers = [becomeActive, resignActive]
    }

    private func startAutoRefreshTimerIfNeeded() {
        guard rootFolderURL != nil else {
            stopAutoRefreshTimer()
            return
        }
        guard refreshTimer == nil else { return }

        let timer = Timer(timeInterval: autoRefreshInterval, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    private func stopAutoRefreshTimer() {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    @discardableResult
    func createNewFile(named rawName: String, in directoryURL: URL? = nil) -> URL? {
        guard let targetDirectory = directoryURL ?? rootFolderURL else { return nil }

        let sanitized = sanitizeName(rawName)
        let baseInput = sanitized.isEmpty ? "Sans titre" : sanitized
        let nsName = baseInput as NSString
        let existingExt = nsName.pathExtension.lowercased()

        let baseTitle: String
        let fileExtension: String
        if textExtensions.contains(existingExt) {
            baseTitle = nsName.deletingPathExtension
            fileExtension = existingExt
        } else {
            baseTitle = baseInput
            fileExtension = "md"
        }

        var candidateURL = targetDirectory.appendingPathComponent("\(baseTitle).\(fileExtension)")
        var counter = 2
        while FileManager.default.fileExists(atPath: candidateURL.path) {
            candidateURL = targetDirectory.appendingPathComponent("\(baseTitle) \(counter).\(fileExtension)")
            counter += 1
        }

        let initialContent = "# \(baseTitle)\n\n"
        do {
            try initialContent.write(to: candidateURL, atomically: true, encoding: .utf8)
            refresh()
            return candidateURL
        } catch {
            return nil
        }
    }

    @discardableResult
    func createNewFolder(named rawName: String, in directoryURL: URL? = nil) -> URL? {
        guard let targetDirectory = directoryURL ?? rootFolderURL else { return nil }

        let sanitized = sanitizeName(rawName)
        let baseName = sanitized.isEmpty ? "Nouveau dossier" : sanitized
        var candidateURL = targetDirectory.appendingPathComponent(baseName, isDirectory: true)
        var counter = 2
        while FileManager.default.fileExists(atPath: candidateURL.path) {
            candidateURL = targetDirectory.appendingPathComponent("\(baseName) \(counter)", isDirectory: true)
            counter += 1
        }

        do {
            try FileManager.default.createDirectory(at: candidateURL, withIntermediateDirectories: false)
            refresh()
            return candidateURL
        } catch {
            return nil
        }
    }

    @discardableResult
    func renameItem(at url: URL, to rawName: String) -> URL? {
        let sanitized = sanitizeName(rawName)
        guard !sanitized.isEmpty else { return nil }

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            return nil
        }

        let finalName: String
        if isDirectory.boolValue {
            finalName = sanitized
        } else {
            let nsNewName = sanitized as NSString
            let newExt = nsNewName.pathExtension.lowercased()
            if allSupportedExtensions.contains(newExt) {
                finalName = sanitized
            } else {
                let originalExt = url.pathExtension.isEmpty ? "md" : url.pathExtension
                finalName = "\(sanitized).\(originalExt)"
            }
        }

        guard finalName != url.lastPathComponent else { return url }

        let destinationURL = url.deletingLastPathComponent().appendingPathComponent(finalName)
        let isCaseOnlyRename = destinationURL.path.lowercased() == url.path.lowercased()

        if !isCaseOnlyRename && FileManager.default.fileExists(atPath: destinationURL.path) {
            return nil
        }

        do {
            try FileManager.default.moveItem(at: url, to: destinationURL)
            refresh()
            return destinationURL
        } catch {
            return nil
        }
    }

    @discardableResult
    func deleteItem(at url: URL) -> Bool {
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            refresh()
            return true
        } catch {
            return false
        }
    }

    private func setRootFolder(_ url: URL) {
        stopAccessingCurrentRoot()
        isAccessingSecurityScope = url.startAccessingSecurityScopedResource()
        rootFolderURL = url
        saveBookmark(for: url)
        refresh()
        startAutoRefreshTimerIfNeeded()
    }

    private func saveBookmark(for url: URL) {
        do {
            let data = try url.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(data, forKey: bookmarkKey)
        } catch {
            if let fallback = try? url.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            ) {
                UserDefaults.standard.set(fallback, forKey: bookmarkKey)
            }
        }
    }

    private func restoreRootFolder() {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return }

        var isStale = false
        let resolvedURL = (try? URL(
            resolvingBookmarkData: data,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )) ?? (try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ))

        guard let url = resolvedURL else { return }
        isAccessingSecurityScope = url.startAccessingSecurityScopedResource()

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            stopAccessingCurrentRoot()
            return
        }

        if isStale {
            saveBookmark(for: url)
        }

        rootFolderURL = url
        refresh()
        startAutoRefreshTimerIfNeeded()
    }

    private func stopAccessingCurrentRoot() {
        if isAccessingSecurityScope, let rootFolderURL {
            rootFolderURL.stopAccessingSecurityScopedResource()
            isAccessingSecurityScope = false
        }
    }

    private func sortNodes(
        lhs: ValentineFileNode,
        rhs: ValentineFileNode,
        sortOrder: ValentineWorkspaceSortOrder
    ) -> Bool {
        switch sortOrder {
        case .name:
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        case .creationDate:
            if lhs.creationDate != rhs.creationDate {
                return lhs.creationDate > rhs.creationDate
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        case .modificationDate:
            if lhs.modificationDate != rhs.modificationDate {
                return lhs.modificationDate > rhs.modificationDate
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    private func scanDirectory(
        at directoryURL: URL,
        hideImgFolder: Bool,
        sortOrder: ValentineWorkspaceSortOrder,
        foldersFirst: Bool
    ) -> [ValentineFileNode] {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: Self.scanResourceKeys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }

        var folders: [ValentineFileNode] = []
        var files: [ValentineFileNode] = []

        for url in contents {
            let values = try? url.resourceValues(forKeys: Self.scanResourceKeySet)
            let isDir = values?.isDirectory ?? false
            let created = values?.creationDate ?? .distantPast
            let modified = values?.contentModificationDate ?? created

            if isDir {
                if hideImgFolder && url.lastPathComponent.lowercased() == ValentineImageStore.folderName {
                    continue
                }
                let subItems = scanDirectory(
                    at: url,
                    hideImgFolder: hideImgFolder,
                    sortOrder: sortOrder,
                    foldersFirst: foldersFirst
                )
                folders.append(
                    ValentineFileNode(
                        id: url,
                        url: url,
                        name: url.lastPathComponent,
                        isDirectory: true,
                        creationDate: created,
                        modificationDate: modified,
                        children: subItems
                    )
                )
            } else {
                let ext = url.pathExtension.lowercased()
                if textExtensions.contains(ext)
                    || Self.exportedExtensions.contains(ext)
                    || ValentineImageStore.isSupportedImageURL(url) {
                    files.append(
                        ValentineFileNode(
                            id: url,
                            url: url,
                            name: url.lastPathComponent,
                            isDirectory: false,
                            creationDate: created,
                            modificationDate: modified,
                            children: nil
                        )
                    )
                }
            }
        }

        if foldersFirst {
            folders.sort { sortNodes(lhs: $0, rhs: $1, sortOrder: sortOrder) }
            files.sort { sortNodes(lhs: $0, rhs: $1, sortOrder: sortOrder) }
            return folders + files
        } else {
            var combined = folders + files
            combined.sort { sortNodes(lhs: $0, rhs: $1, sortOrder: sortOrder) }
            return combined
        }
    }
}
