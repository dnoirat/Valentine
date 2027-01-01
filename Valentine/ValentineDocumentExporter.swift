import AppKit
import UniformTypeIdentifiers
import PDFKit

enum ValentineExportFormat {
    case html
    case pdf
    case txt

    var fileExtension: String {
        switch self {
        case .html: return "html"
        case .pdf:  return "pdf"
        case .txt:  return "txt"
        }
    }

    var contentType: UTType {
        switch self {
        case .html: return .html
        case .pdf:  return .pdf
        case .txt:  return .plainText
        }
    }

    var panelTitle: String {
        switch self {
        case .html: return "Exporter en HTML"
        case .pdf:  return "Exporter en PDF"
        case .txt:  return "Exporter en texte brut"
        }
    }
}

@MainActor
final class ValentineDocumentExporter {
    static let shared = ValentineDocumentExporter()

    private init() {}

    // MARK: - Point d'entrée UI (NSSavePanel)

    func export(
        markdown: String,
        sourceURL: URL?,
        format: ValentineExportFormat,
        presentingWindow: NSWindow? = nil
    ) {
        let targetWindow = presentingWindow ?? NSApp.keyWindow
        let baseName = sourceURL?.deletingPathExtension().lastPathComponent ?? "Document"
        let savePanel = NSSavePanel()
        savePanel.title = format.panelTitle
        savePanel.nameFieldStringValue = "\(baseName).\(format.fileExtension)"
        savePanel.allowedContentTypes = [format.contentType]
        savePanel.canCreateDirectories = true
        savePanel.isExtensionHidden = false

        let handleSave: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard response == .OK, let destinationURL = savePanel.url, let self else { return }

            switch format {
            case .html:
                let typography = ValentineTypographySettings.shared
                let htmlDocument = ValentineMarkdownHTMLConverter.convert(
                    markdown: markdown,
                    documentTitle: baseName,
                    sourceFileURL: sourceURL,
                    headingFontFamily: typography.headingFontFamily,
                    firstLineIndentCharacters: typography.firstLineIndentCharacters,
                    isHyphenationEnabled: typography.isHyphenationEnabled,
                    forceLightTheme: true
                )
                do {
                    try htmlDocument.write(to: destinationURL, atomically: true, encoding: .utf8)
                } catch {
                    self.presentExportError(error, in: targetWindow)
                }

            case .pdf:
                do {
                    let pdfData = try ValentineCoreGraphicsPDFRenderer.render(
                        markdown: markdown,
                        documentTitle: baseName,
                        sourceFileURL: sourceURL
                    )
                    try pdfData.write(to: destinationURL, options: .atomic)
                } catch {
                    self.presentExportError(error, in: targetWindow)
                }

            case .txt:
                let plainText = Self.convertMarkdownToPlainText(markdown)
                do {
                    try plainText.write(to: destinationURL, atomically: true, encoding: .utf8)
                } catch {
                    self.presentExportError(error, in: targetWindow)
                }
            }
        }

        if let window = targetWindow {
            savePanel.beginSheetModal(for: window, completionHandler: handleSave)
        } else {
            handleSave(savePanel.runModal())
        }
    }

    func exportFile(at fileURL: URL, format: ValentineExportFormat, presentingWindow: NSWindow? = nil) {
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
        export(markdown: content, sourceURL: fileURL, format: format, presentingWindow: presentingWindow)
    }

    func printDocument(
        markdown: String,
        sourceURL: URL?,
        presentingWindow: NSWindow? = nil
    ) {
        let targetWindow = presentingWindow ?? NSApp.keyWindow
        let baseName = sourceURL?.deletingPathExtension().lastPathComponent ?? "Document"

        do {
            let pdfData = try ValentineCoreGraphicsPDFRenderer.render(
                markdown: markdown,
                documentTitle: baseName,
                sourceFileURL: sourceURL
            )
            guard let pdfDocument = PDFDocument(data: pdfData) else { return }

            let printInfo = NSPrintInfo.shared.copy() as! NSPrintInfo
            printInfo.paperSize = NSSize(width: 595.28, height: 841.89) // A4
            printInfo.topMargin = 0
            printInfo.bottomMargin = 0
            printInfo.leftMargin = 0
            printInfo.rightMargin = 0
            printInfo.isHorizontallyCentered = true
            printInfo.isVerticallyCentered = true

            if let operation = pdfDocument.printOperation(for: printInfo, scalingMode: .pageScaleNone, autoRotate: false) {
                operation.showsPrintPanel = true
                operation.showsProgressPanel = true
                if let window = targetWindow {
                    operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
                } else {
                    operation.run()
                }
            }
        } catch {
            presentExportError(error, in: targetWindow)
        }
    }

    private func presentExportError(_ error: Error, in window: NSWindow?) {
        let alert = NSAlert(error: error)
        if let window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    // MARK: - Conversion Markdown -> Texte brut (.txt)

    private static func convertMarkdownToPlainText(_ markdown: String) -> String {
        var text = markdown.replacingOccurrences(of: "\r\n", with: "\n")

        // 1. Retirer les commentaires Obsidian (%%...%%) et HTML (<!--...-->)
        text = replaceRegex(#"%%[\s\S]*?%%"#, in: text, with: "")
        text = replaceRegex(#"<!--[\s\S]*?-->"#, in: text, with: "")

        // 2. Retirer le frontmatter YAML en début de fichier
        text = replaceRegex(#"\A---[ \t]*\n[\s\S]*?\n(?:---|\.\.\.)[ \t]*(?:\n|\z)"#, in: text, with: "")

        // 3. Traiter ligne par ligne (blocs de code, titres, citations, filets, tâches)
        let rawLines = text.components(separatedBy: "\n")
        var outputLines: [String] = []
        var inCodeBlock = false
        var activeFenceChar: Character?

        for line in rawLines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Ouverture / fermeture d'un bloc de code ``` ou ~~~
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                let fenceChar = trimmed.first!
                if !inCodeBlock {
                    inCodeBlock = true
                    activeFenceChar = fenceChar
                } else if fenceChar == activeFenceChar {
                    inCodeBlock = false
                    activeFenceChar = nil
                }
                continue
            }

            if inCodeBlock {
                outputLines.append(line)
                continue
            }

            // Ignorer les filets horizontaux (---, ***, ___)
            if matchesRegex(#"^[ \t]*([-*_])(?:\s*\1){2,}[ \t]*$"#, in: line) {
                outputLines.append("")
                continue
            }

            // Ignorer les lignes de séparation de tableau (| --- | --- |)
            if matchesRegex(#"^[ \t]*\|?(?:[ \t]*:?-{3,}:?[ \t]*\|)+[ \t]*:?-{3,}:?[ \t]*\|?[ \t]*$"#, in: line) {
                continue
            }

            var cleaned = line

            // Retirer les marqueurs de citation >
            cleaned = replaceRegex(#"^[ \t]*(?:>[ \t]*)+"#, in: cleaned, with: "")

            // Retirer les # des titres
            cleaned = replaceRegex(#"^[ \t]*#{1,6}[ \t]+"#, in: cleaned, with: "")

            // Simplifier les cases à cocher (- [ ] / - [x])
            cleaned = replaceRegex(#"^([ \t]*)[-*+][ \t]+\[[ xX]\][ \t]+"#, in: cleaned, with: "$1- ")

            // Nettoyer les lignes de définition (: Définition)
            cleaned = replaceRegex(#"^:[ \t]+"#, in: cleaned, with: "")

            // Images ![alt](url) -> alt
            cleaned = replaceRegex(#"!\[([^\]]*)\]\((?:[^)\s]+)(?:\s+"[^"]*")?\)"#, in: cleaned, with: "$1")

            // Liens [texte](url) -> texte
            cleaned = replaceRegex(#"\[([^\]]+)\]\((?:[^)\s]+)(?:\s+"[^"]*")?\)"#, in: cleaned, with: "$1")

            // Liens automatiques <https://...> -> https://...
            cleaned = replaceRegex(#"<(https?://[^\s<>]+)>"#, in: cleaned, with: "$1")

            // Définitions et appels de notes de bas de page [^id]
            cleaned = replaceRegex(#"^\[\^([^\]]+)\]:[ \t]*"#, in: cleaned, with: "[$1] ")
            cleaned = replaceRegex(#"\[\^([^\]]+)\]"#, in: cleaned, with: "[$1]")

            // Retirer les balises HTML (<kbd>, <mark>, <details>, <summary>, etc.)
            cleaned = replaceRegex(#"</?[a-zA-Z][a-zA-Z0-9-]*(?:\s+[^<>]*)?/?>"#, in: cleaned, with: "")

            // Retirer les marqueurs inline (code, gras, italique, biffé, souligné, surligné)
            cleaned = replaceRegex(#"`([^`\n]+)`"#, in: cleaned, with: "$1")
            cleaned = replaceRegex(#"==([^=\n]+)=="#, in: cleaned, with: "$1")
            cleaned = replaceRegex(#"~~([^~\n]+)~~"#, in: cleaned, with: "$1")
            cleaned = replaceRegex(#"(?<!~)~(?!~|\s)([^~\n]+?)(?<!~|\s)~(?!~)"#, in: cleaned, with: "$1")
            cleaned = replaceRegex(#"(\*\*\*|___)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s)\1"#, in: cleaned, with: "$2")
            cleaned = replaceRegex(#"\*\*([^\*\n]+?)\*\*"#, in: cleaned, with: "$1")
            cleaned = replaceRegex(#"__([^_\n]+?)__"#, in: cleaned, with: "$1")
            cleaned = replaceRegex(#"(?<!\*)\*(?!\*|\s)([^\*\n]+?)(?<!\*|\s)\*(?!\*)"#, in: cleaned, with: "$1")
            cleaned = replaceRegex(#"(?<!_)_(?!_|\s)([^_\n]+?)(?<!_|\s)_(?!_)"#, in: cleaned, with: "$1")

            // Retirer les échappements Markdown courants (\*, \_, \|, etc.)
            cleaned = replaceRegex(#"\\([\\`*_{}\[\]()#+\-.!|>~])"#, in: cleaned, with: "$1")

            outputLines.append(cleaned)
        }

        // 4. Réduire les suites de plus de 2 sauts de ligne à un seul paragraphe vide
        var result = outputLines.joined(separator: "\n")
        result = replaceRegex(#"\n{3,}"#, in: result, with: "\n\n")
        return result.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    private static func replaceRegex(_ pattern: String, in text: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }

    private static func matchesRegex(_ pattern: String, in text: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.firstMatch(in: text, options: [], range: range) != nil
    }
}
