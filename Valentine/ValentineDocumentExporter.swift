import AppKit
import UniformTypeIdentifiers
import PDFKit

enum ValentineExportFormat {
    case html
    case pdf

    var fileExtension: String {
        switch self {
        case .html: return "html"
        case .pdf:  return "pdf"
        }
    }

    var contentType: UTType {
        switch self {
        case .html: return .html
        case .pdf:  return .pdf
        }
    }

    var panelTitle: String {
        switch self {
        case .html: return "Exporter en HTML"
        case .pdf:  return "Exporter en PDF"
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
                                backgroundPreset: .system,
                                headingFontFamily: typography.headingFontFamily,
                                firstLineIndentCharacters: typography.firstLineIndentCharacters,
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
}
