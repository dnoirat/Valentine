import AppKit
import Foundation
import UniformTypeIdentifiers

enum ValentineImageStoreError: LocalizedError {
    case unsupportedFormat
    case encodingFailed
    case copyFailed

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat:
            return "Seuls les fichiers JPG et PNG sont pris en charge."
        case .encodingFailed:
            return "Impossible d'encoder l'image."
        case .copyFailed:
            return "Impossible de copier l'image dans le dossier ressources."
        }
    }
}

final class ValentineImageStore {
    static let shared = ValentineImageStore()
    static let folderName = "ressources"
    static let filePrefix = "img-"
    static let supportedExtensions: Set<String> = ["png", "jpg", "jpeg"]

    private let cache = NSCache<NSURL, NSImage>()
    private let fileManager = FileManager.default

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    private init() {
        cache.countLimit = 64
    }

    // MARK: - Validation des formats

    static func isSupportedImageURL(_ url: URL) -> Bool {
        supportedExtensions.contains(url.pathExtension.lowercased())
    }

    // MARK: - Répertoire "ressources"

    /// Retourne l'URL du dossier `ressources` à côté du fichier `.md` (ou un dossier temporaire pour un brouillon) et le crée si nécessaire.
    func ensureResourcesDirectory(for documentURL: URL?) throws -> URL {
        let baseDirectory: URL
        if let documentURL {
            baseDirectory = documentURL.deletingLastPathComponent()
        } else {
            baseDirectory = fileManager.temporaryDirectory
                .appendingPathComponent("ValentineBrouillons", isDirectory: true)
        }

        let resourcesURL = baseDirectory.appendingPathComponent(Self.folderName, isDirectory: true)
        if !fileManager.fileExists(atPath: resourcesURL.path) {
            try fileManager.createDirectory(at: resourcesURL, withIntermediateDirectories: true)
        }
        return resourcesURL
    }

    // MARK: - Enregistrement d'images

    /// Copie un fichier JPG ou PNG existant dans `ressources/` avec un nom horodaté `img-...` et retourne le chemin relatif Markdown.
    @discardableResult
    func importImageFile(from sourceURL: URL, for documentURL: URL?) throws -> (savedURL: URL, relativeMarkdownPath: String) {
        let ext = sourceURL.pathExtension.lowercased()
        guard Self.supportedExtensions.contains(ext) else {
            throw ValentineImageStoreError.unsupportedFormat
        }

        let normalizedExt = (ext == "jpeg") ? "jpg" : ext
        let resourcesDir = try ensureResourcesDirectory(for: documentURL)
        let destinationURL = uniqueDestinationURL(in: resourcesDir, extension: normalizedExt)

        do {
            try fileManager.copyItem(at: sourceURL, to: destinationURL)
        } catch {
            throw ValentineImageStoreError.copyFailed
        }

        let relativePath = "\(Self.folderName)/\(destinationURL.lastPathComponent)"
        return (destinationURL, relativePath)
    }

    /// Enregistre une `NSImage` (issue du presse-papier ou d'un glisser-déposer) dans `ressources/` en PNG (ou JPG si demandé) et retourne le chemin relatif Markdown.
    @discardableResult
    func saveImage(
        _ image: NSImage,
        preferredExtension: String = "png",
        for documentURL: URL?
    ) throws -> (savedURL: URL, relativeMarkdownPath: String) {
        let lowerExt = preferredExtension.lowercased()
        let ext = (lowerExt == "jpg" || lowerExt == "jpeg") ? "jpg" : "png"

        guard let tiffData = image.tiffRepresentation,
              let bitmapRep = NSBitmapImageRep(data: tiffData) else {
            throw ValentineImageStoreError.encodingFailed
        }

        let encodedData: Data?
        if ext == "jpg" {
            encodedData = bitmapRep.representation(using: .jpeg, properties: [.compressionFactor: 0.90])
        } else {
            encodedData = bitmapRep.representation(using: .png, properties: [:])
        }

        guard let data = encodedData else {
            throw ValentineImageStoreError.encodingFailed
        }

        let resourcesDir = try ensureResourcesDirectory(for: documentURL)
        let destinationURL = uniqueDestinationURL(in: resourcesDir, extension: ext)
        try data.write(to: destinationURL, options: .atomic)

        cache.setObject(image, forKey: destinationURL as NSURL)

        let relativePath = "\(Self.folderName)/\(destinationURL.lastPathComponent)"
        return (destinationURL, relativePath)
    }

    /// Déplace les images d'un brouillon non enregistré vers le dossier `ressources/` du fichier `.md` fraîchement sauvegardé et met à jour les liens dans le texte.
    func migrateDraftImagesIfNeeded(in markdownText: inout String, savedDocumentURL: URL) {
        let draftResourcesDir = fileManager.temporaryDirectory
            .appendingPathComponent("ValentineBrouillons", isDirectory: true)
            .appendingPathComponent(Self.folderName, isDirectory: true)

        guard fileManager.fileExists(atPath: draftResourcesDir.path),
              let files = try? fileManager.contentsOfDirectory(at: draftResourcesDir, includingPropertiesForKeys: nil),
              !files.isEmpty else {
            return
        }

        guard let targetResourcesDir = try? ensureResourcesDirectory(for: savedDocumentURL) else { return }

        for fileURL in files where Self.isSupportedImageURL(fileURL) {
            let oldRelative = "\(Self.folderName)/\(fileURL.lastPathComponent)"
            guard markdownText.contains(oldRelative) else { continue }

            let destinationURL = uniqueDestinationURL(
                in: targetResourcesDir,
                extension: fileURL.pathExtension.lowercased()
            )
            if (try? fileManager.moveItem(at: fileURL, to: destinationURL)) != nil {
                let newRelative = "\(Self.folderName)/\(destinationURL.lastPathComponent)"
                markdownText = markdownText.replacingOccurrences(of: oldRelative, with: newRelative)
            }
        }
    }

    // MARK: - Résolution et chargement asynchrone

    func resolveImageURL(from path: String, relativeTo documentURL: URL?) -> URL? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let decoded = trimmed.removingPercentEncoding ?? trimmed
        if decoded.hasPrefix("/") {
            let url = URL(fileURLWithPath: decoded)
            return Self.isSupportedImageURL(url) ? url : nil
        }

        if let documentURL {
            let baseDir = documentURL.deletingLastPathComponent()
            let resolved = baseDir.appendingPathComponent(decoded).standardizedFileURL
            return Self.isSupportedImageURL(resolved) ? resolved : nil
        }

        let draftBase = fileManager.temporaryDirectory.appendingPathComponent("ValentineBrouillons", isDirectory: true)
        let resolved = draftBase.appendingPathComponent(decoded).standardizedFileURL
        return Self.isSupportedImageURL(resolved) ? resolved : nil
    }

    func loadImage(at url: URL, completion: @escaping (NSImage?) -> Void) {
        let key = url as NSURL
        if let cached = cache.object(forKey: key) {
            completion(cached)
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let image = NSImage(contentsOf: url) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            self?.cache.setObject(image, forKey: key)
            DispatchQueue.main.async {
                completion(image)
            }
        }
    }
    
    func cachedImage(for url: URL) -> NSImage? {
            cache.object(forKey: url as NSURL)
        }

        func cachedOrSynchronouslyLoadedImage(at url: URL) -> NSImage? {
            let key = url as NSURL
            if let cached = cache.object(forKey: key) {
                return cached
            }
            guard let image = NSImage(contentsOf: url) else { return nil }
            cache.setObject(image, forKey: key)
            return image
        }
    
    // MARK: - Génération de nom horodaté unique

    private func uniqueDestinationURL(in directory: URL, extension ext: String, date: Date = Date()) -> URL {
        let stamp = Self.timestampFormatter.string(from: date)
        let baseName = "\(Self.filePrefix)\(stamp)"

        var candidate = directory.appendingPathComponent("\(baseName).\(ext)")
        var counter = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(baseName)-\(counter).\(ext)")
            counter += 1
        }
        return candidate
    }
    
    // MARK: - Largeurs personnalisées d'affichage dans l'éditeur

        private static let customWidthsKey = "valentine.images.customWidths"

        func customDisplayWidth(for relativePath: String) -> CGFloat? {
            let dict = UserDefaults.standard.dictionary(forKey: Self.customWidthsKey) as? [String: Double]
            guard let value = dict?[relativePath], value > 0 else { return nil }
            return CGFloat(value)
        }

        func setCustomDisplayWidth(_ width: CGFloat?, for relativePath: String) {
            var dict = (UserDefaults.standard.dictionary(forKey: Self.customWidthsKey) as? [String: Double]) ?? [:]
            if let width, width > 0 {
                dict[relativePath] = Double(round(width))
            } else {
                dict.removeValue(forKey: relativePath)
            }
            UserDefaults.standard.set(dict, forKey: Self.customWidthsKey)
        }
}
