import AppKit
import CoreGraphics
import CoreText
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
                let htmlDocument = ValentineMarkdownHTMLConverter.convert(
                    markdown: markdown,
                    documentTitle: baseName,
                    sourceFileURL: sourceURL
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

    private func presentExportError(_ error: Error, in window: NSWindow?) {
        let alert = NSAlert(error: error)
        if let window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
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
}

// MARK: - Moteur PDF vectoriel pur CoreGraphics (A4)

@MainActor
enum ValentineCoreGraphicsPDFRenderer {
    // Dimensions A4 exactes en points (210 × 297 mm)
    private static let pageWidth: CGFloat = 595.28
    private static let pageHeight: CGFloat = 841.89
    private static let topMargin: CGFloat = 56.69     // 2,0 cm
    private static let bottomMargin: CGFloat = 56.69  // 2,0 cm
    private static let leftMargin: CGFloat = 70.87    // 2,5 cm
    private static let rightMargin: CGFloat = 70.87   // 2,5 cm

    private static var contentWidth: CGFloat { pageWidth - leftMargin - rightMargin } // 453.54 pt (16,0 cm)
    private static var contentTopY: CGFloat { pageHeight - topMargin }               // 785.20 pt
    private static var contentBottomY: CGFloat { bottomMargin }                      // 56.69 pt

    // Palette éditoriale Valentine
    private static let accentColor = NSColor(calibratedWhite: 0.34, alpha: 1.0)
    private static let inkColor = NSColor(calibratedRed: 0.102, green: 0.102, blue: 0.110, alpha: 1.0)
    private static let secondaryColor = NSColor(calibratedWhite: 0.38, alpha: 1.0)
    private static let codeFillColor = NSColor(calibratedRed: 0.969, green: 0.965, blue: 0.953, alpha: 1.0)
    private static let codeBorderColor = NSColor(calibratedWhite: 0.84, alpha: 1.0)
    private static let inlineCodeFill = NSColor(calibratedWhite: 0.93, alpha: 1.0)
    private static let highlightFill = NSColor(calibratedRed: 1.0, green: 0.94, blue: 0.30, alpha: 0.85)
    private static let tableHeaderFill = NSColor(calibratedWhite: 0.945, alpha: 1.0)
    private static let tableEvenRowFill = NSColor(calibratedWhite: 0.98, alpha: 1.0)
    private static let tableGridColor = NSColor(calibratedWhite: 0.80, alpha: 1.0)

    // Expressions régulières
    private static let headingRegex = try! NSRegularExpression(pattern: #"^(#{1,6})[ \t]+(.*)$"#)
    private static let hrRegex = try! NSRegularExpression(pattern: #"^[ \t]*([-*_])(?:\s*\1){2,}[ \t]*$"#)
    private static let taskRegex = try! NSRegularExpression(pattern: #"^([ \t]*)[-*+][ \t]+\[([ xX])\][ \t]+(.*)$"#)
    private static let bulletRegex = try! NSRegularExpression(pattern: #"^([ \t]*)[-*+][ \t]+(.*)$"#)
    private static let numberedRegex = try! NSRegularExpression(pattern: #"^([ \t]*)(\d+\.)[ \t]+(.*)$"#)
    private static let blockquoteRegex = try! NSRegularExpression(pattern: #"^[ \t]*>[ \t]+(.*)$"#)
    private static let footnoteDefRegex = try! NSRegularExpression(pattern: #"^\[\^([^\]]+)\]:[ \t]*(.*)$"#)
    private static let footnoteRefRegex = try! NSRegularExpression(pattern: #"\[\^([^\]]+)\]"#)
    private static let imageLineRegex = try! NSRegularExpression(pattern: #"^[ \t]*!\[([^\]]*)\]\(([^)\s]+)(?:\s+"([^"]*)")?\)[ \t]*$"#)
    private static let separatorCellRegex = try! NSRegularExpression(pattern: #"^:?-{3,}:?$"#)

    private static func makePDFFont(size: CGFloat, weight: NSFont.Weight = .regular, italic: Bool = false) -> NSFont {
        var font = NSFont(name: "Arial", size: size) ?? NSFont.systemFont(ofSize: size, weight: weight)
        let manager = NSFontManager.shared
        if weight == .bold {
            font = manager.convert(font, toHaveTrait: .boldFontMask)
        }
        if italic {
            font = manager.convert(font, toHaveTrait: .italicFontMask)
        }
        return font
    }

    private final class PDFPageCursor {
        let context: CGContext
        let mediaBox: CGRect
        let topY: CGFloat
        let bottomY: CGFloat
        var y: CGFloat
        var hasOpenPage = false

        init(context: CGContext, mediaBox: CGRect, topY: CGFloat, bottomY: CGFloat) {
            self.context = context
            self.mediaBox = mediaBox
            self.topY = topY
            self.bottomY = bottomY
            self.y = topY
        }

        func beginNewPage() {
            if hasOpenPage {
                context.endPDFPage()
            }
            context.beginPDFPage(nil)
            hasOpenPage = true
            context.saveGState()
            context.setFillColor(NSColor.white.cgColor)
            context.fill(mediaBox)
            context.restoreGState()
            y = topY
        }

        func ensureVerticalSpace(_ neededHeight: CGFloat) {
            if !hasOpenPage {
                beginNewPage()
                return
            }
            if y - neededHeight < bottomY && y < topY {
                beginNewPage()
            }
        }
    }

    private enum DocumentElement {
        case heading(level: Int, text: String)
        case paragraph(text: String)
        case blockquote(text: String)
        case taskItem(indentLevel: Int, isChecked: Bool, text: String)
        case bulletItem(indentLevel: Int, text: String)
        case numberedItem(indentLevel: Int, marker: String, text: String)
        case codeBlock(code: String)
        case horizontalRule
        case table(headers: [String], alignments: [NSTextAlignment], rows: [[String]])
        case image(url: URL, caption: String)
        case footnotesSection(items: [(number: Int, text: String)])
    }

    static func render(
        markdown: String,
        documentTitle: String,
        sourceFileURL: URL?
    ) throws -> Data {
        let parsed = parseElements(from: markdown, sourceFileURL: sourceFileURL)
        let elements = parsed.elements
        let footnoteNumbers = parsed.footnoteNumbers

        let pdfData = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        let pdfInfo: [CFString: Any] = [
            kCGPDFContextTitle: documentTitle,
            kCGPDFContextCreator: "Valentine"
        ]

        guard let consumer = CGDataConsumer(data: pdfData),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, pdfInfo as CFDictionary) else {
            throw CocoaError(.fileWriteUnknown)
        }

        let baseSize: CGFloat = 11.0
        let regularFont = makePDFFont(size: baseSize, weight: .regular)
        let boldFont = makePDFFont(size: baseSize, weight: .bold)
        let italicFont = makePDFFont(size: baseSize, weight: .regular, italic: true)
        let boldItalicFont = makePDFFont(size: baseSize, weight: .bold, italic: true)
        let codeFont = ValentineFontFamily.courierPrime.makeFont(size: 9.5, weight: .regular)

        let cursor = PDFPageCursor(
            context: ctx,
            mediaBox: mediaBox,
            topY: contentTopY,
            bottomY: contentBottomY
        )
        cursor.beginNewPage()

        for (index, element) in elements.enumerated() {
            let isFirstOnPage = (cursor.y == contentTopY)

            switch element {
            case .heading(let level, let rawText):
                let sizes: [Int: CGFloat] = [
                    1: 27.5,
                    2: 22.0,
                    3: 19.25,
                    4: 16.5,
                    5: 13.75,
                    6: 12.5
                ]
                let hSize = sizes[level] ?? 11.0
                let hFont = makePDFFont(size: hSize, weight: level <= 4 ? .bold : .regular)
                let hItalic = makePDFFont(size: hSize, weight: level <= 4 ? .bold : .regular, italic: true)
                let hColor = level >= 5 ? secondaryColor : inkColor

                let spaceBefore: CGFloat = isFirstOnPage ? 0 : (level <= 2 ? 16 : 12)
                let spaceAfter: CGFloat = 6

                let attr = makeStyledText(
                    rawText,
                    baseFont: hFont,
                    boldFont: hFont,
                    italicFont: hItalic,
                    boldItalicFont: hItalic,
                    codeFont: codeFont,
                    baseColor: hColor,
                    lineSpacing: 3,
                    footnoteNumbers: footnoteNumbers
                )
                let textHeight = measureTextHeight(attr, width: contentWidth)
                cursor.ensureVerticalSpace(spaceBefore + textHeight + spaceAfter + 28)

                if cursor.y < contentTopY {
                    cursor.y -= spaceBefore
                }
                drawText(attr, in: CGRect(x: leftMargin, y: cursor.y - textHeight, width: contentWidth, height: textHeight), context: ctx)
                cursor.y -= (textHeight + spaceAfter)

            case .paragraph(let rawText):
                let attr = makeStyledText(
                    rawText,
                    baseFont: regularFont,
                    boldFont: boldFont,
                    italicFont: italicFont,
                    boldItalicFont: boldItalicFont,
                    codeFont: codeFont,
                    baseColor: inkColor,
                    lineSpacing: 4.5,
                    footnoteNumbers: footnoteNumbers
                )
                drawPaginatedText(
                    attr,
                    x: leftMargin,
                    width: contentWidth,
                    spaceAfter: 10,
                    cursor: cursor
                )

            case .blockquote(let rawText):
                let indent: CGFloat = 16
                let barOffset: CGFloat = 5
                let quoteWidth = contentWidth - indent
                let spaceBefore: CGFloat = isFirstOnPage ? 0 : 4
                let spaceAfter: CGFloat = 11

                let attr = makeStyledText(
                    rawText,
                    baseFont: italicFont,
                    boldFont: boldItalicFont,
                    italicFont: italicFont,
                    boldItalicFont: boldItalicFont,
                    codeFont: codeFont,
                    baseColor: secondaryColor,
                    lineSpacing: 4,
                    footnoteNumbers: footnoteNumbers
                )
                let textHeight = measureTextHeight(attr, width: quoteWidth)
                cursor.ensureVerticalSpace(spaceBefore + textHeight + spaceAfter)

                if cursor.y < contentTopY {
                    cursor.y -= spaceBefore
                }

                ctx.saveGState()
                ctx.setFillColor(accentColor.cgColor)
                ctx.fill(CGRect(x: leftMargin + barOffset, y: cursor.y - textHeight, width: 2.2, height: textHeight))
                ctx.restoreGState()

                drawText(attr, in: CGRect(x: leftMargin + indent, y: cursor.y - textHeight, width: quoteWidth, height: textHeight), context: ctx)
                cursor.y -= (textHeight + spaceAfter)

            case .taskItem(let indentLevel, let isChecked, let rawText):
                let levelOffset = CGFloat(min(indentLevel, 6)) * 16
                let baseX = leftMargin + levelOffset
                let textIndent: CGFloat = 20
                let itemWidth = max(60, contentWidth - levelOffset - textIndent)
                let isNextTask: Bool = {
                    guard index + 1 < elements.count else { return false }
                    if case .taskItem = elements[index + 1] { return true }
                    return false
                }()
                let spaceAfter: CGFloat = isNextTask ? 4.5 : 10

                let attr = makeStyledText(
                    rawText,
                    baseFont: regularFont,
                    boldFont: boldFont,
                    italicFont: italicFont,
                    boldItalicFont: boldItalicFont,
                    codeFont: codeFont,
                    baseColor: isChecked ? secondaryColor : inkColor,
                    lineSpacing: 4,
                    footnoteNumbers: footnoteNumbers
                )
                let finalAttr: NSAttributedString
                if isChecked {
                    let mutable = NSMutableAttributedString(attributedString: attr)
                    mutable.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: 0, length: mutable.length))
                    finalAttr = mutable
                } else {
                    finalAttr = attr
                }

                let textHeight = measureTextHeight(finalAttr, width: itemWidth)
                cursor.ensureVerticalSpace(textHeight + spaceAfter)

                let boxSize: CGFloat = 9.5
                let firstLineCenterY = cursor.y - (regularFont.ascender * 0.62)
                let boxRect = CGRect(
                    x: baseX + 3,
                    y: firstLineCenterY - (boxSize / 2),
                    width: boxSize,
                    height: boxSize
                )
                let boxPath = CGPath(roundedRect: boxRect, cornerWidth: 2, cornerHeight: 2, transform: nil)

                ctx.saveGState()
                if isChecked {
                    ctx.setFillColor(accentColor.cgColor)
                    ctx.addPath(boxPath)
                    ctx.fillPath()

                    ctx.setStrokeColor(NSColor.white.cgColor)
                    ctx.setLineWidth(1.3)
                    ctx.setLineCap(.round)
                    ctx.setLineJoin(.round)
                    ctx.move(to: CGPoint(x: boxRect.minX + boxSize * 0.24, y: boxRect.midY))
                    ctx.addLine(to: CGPoint(x: boxRect.minX + boxSize * 0.44, y: boxRect.minY + boxSize * 0.28))
                    ctx.addLine(to: CGPoint(x: boxRect.minX + boxSize * 0.78, y: boxRect.maxY - boxSize * 0.26))
                    ctx.strokePath()
                } else {
                    ctx.setStrokeColor(secondaryColor.cgColor)
                    ctx.setLineWidth(1.0)
                    ctx.addPath(boxPath)
                    ctx.strokePath()
                }
                ctx.restoreGState()

                drawText(finalAttr, in: CGRect(x: baseX + textIndent, y: cursor.y - textHeight, width: itemWidth, height: textHeight), context: ctx)
                cursor.y -= (textHeight + spaceAfter)

            case .bulletItem(let indentLevel, let rawText):
                let levelOffset = CGFloat(min(indentLevel, 6)) * 16
                let baseX = leftMargin + levelOffset
                let textIndent: CGFloat = 18
                let itemWidth = max(60, contentWidth - levelOffset - textIndent)
                let isNextBullet: Bool = {
                    guard index + 1 < elements.count else { return false }
                    if case .bulletItem = elements[index + 1] { return true }
                    return false
                }()
                let spaceAfter: CGFloat = isNextBullet ? 4.5 : 10

                let attr = makeStyledText(
                    rawText,
                    baseFont: regularFont,
                    boldFont: boldFont,
                    italicFont: italicFont,
                    boldItalicFont: boldItalicFont,
                    codeFont: codeFont,
                    baseColor: inkColor,
                    lineSpacing: 4,
                    footnoteNumbers: footnoteNumbers
                )
                let textHeight = measureTextHeight(attr, width: itemWidth)
                cursor.ensureVerticalSpace(textHeight + spaceAfter)

                let bulletRadius: CGFloat = 2.1
                let firstLineCenterY = cursor.y - (regularFont.ascender * 0.62)
                let bulletRect = CGRect(
                    x: baseX + 5,
                    y: firstLineCenterY - bulletRadius,
                    width: bulletRadius * 2,
                    height: bulletRadius * 2
                )

                ctx.saveGState()
                if indentLevel == 0 {
                    ctx.setFillColor(accentColor.cgColor)
                    ctx.fillEllipse(in: bulletRect)
                } else if indentLevel == 1 {
                    ctx.setStrokeColor(accentColor.cgColor)
                    ctx.setLineWidth(0.9)
                    ctx.strokeEllipse(in: bulletRect)
                } else {
                    ctx.setFillColor(accentColor.cgColor)
                    ctx.fill(bulletRect)
                }
                ctx.restoreGState()

                drawText(attr, in: CGRect(x: baseX + textIndent, y: cursor.y - textHeight, width: itemWidth, height: textHeight), context: ctx)
                cursor.y -= (textHeight + spaceAfter)

            case .numberedItem(let indentLevel, let marker, let rawText):
                let levelOffset = CGFloat(min(indentLevel, 6)) * 16
                let baseX = leftMargin + levelOffset
                let markerAttr = NSAttributedString(
                    string: marker,
                    attributes: [.font: boldFont, .foregroundColor: accentColor]
                )
                let markerWidth = ceil(markerAttr.size().width) + 7
                let textIndent = max(22, markerWidth + 4)
                let itemWidth = max(60, contentWidth - levelOffset - textIndent)
                let isNextNumbered: Bool = {
                    guard index + 1 < elements.count else { return false }
                    if case .numberedItem = elements[index + 1] { return true }
                    return false
                }()
                let spaceAfter: CGFloat = isNextNumbered ? 4.5 : 10

                let attr = makeStyledText(
                    rawText,
                    baseFont: regularFont,
                    boldFont: boldFont,
                    italicFont: italicFont,
                    boldItalicFont: boldItalicFont,
                    codeFont: codeFont,
                    baseColor: inkColor,
                    lineSpacing: 4,
                    footnoteNumbers: footnoteNumbers
                )
                let textHeight = measureTextHeight(attr, width: itemWidth)
                let markerHeight = measureTextHeight(markerAttr, width: markerWidth)
                cursor.ensureVerticalSpace(textHeight + spaceAfter)

                drawText(markerAttr, in: CGRect(x: baseX + 2, y: cursor.y - markerHeight, width: markerWidth, height: markerHeight), context: ctx)
                drawText(attr, in: CGRect(x: baseX + textIndent, y: cursor.y - textHeight, width: itemWidth, height: textHeight), context: ctx)
                cursor.y -= (textHeight + spaceAfter)

            case .codeBlock(let code):
                let padX: CGFloat = 12
                let padY: CGFloat = 10
                let spaceBefore: CGFloat = isFirstOnPage ? 0 : 4
                let spaceAfter: CGFloat = 12

                let pStyle = NSMutableParagraphStyle()
                pStyle.lineSpacing = 3
                let codeAttr = NSAttributedString(
                    string: code.isEmpty ? " " : code,
                    attributes: [
                        .font: codeFont,
                        .foregroundColor: inkColor,
                        .paragraphStyle: pStyle
                    ]
                )
                let innerWidth = contentWidth - (padX * 2)
                let textHeight = measureTextHeight(codeAttr, width: innerWidth)
                let boxHeight = textHeight + (padY * 2)

                cursor.ensureVerticalSpace(spaceBefore + boxHeight + spaceAfter)
                if cursor.y < contentTopY {
                    cursor.y -= spaceBefore
                }

                let boxRect = CGRect(x: leftMargin, y: cursor.y - boxHeight, width: contentWidth, height: boxHeight)
                let roundedPath = CGPath(roundedRect: boxRect, cornerWidth: 4, cornerHeight: 4, transform: nil)

                ctx.saveGState()
                ctx.setFillColor(codeFillColor.cgColor)
                ctx.addPath(roundedPath)
                ctx.fillPath()

                ctx.setStrokeColor(codeBorderColor.cgColor)
                ctx.setLineWidth(0.6)
                ctx.addPath(roundedPath)
                ctx.strokePath()
                ctx.restoreGState()

                drawText(
                    codeAttr,
                    in: CGRect(x: leftMargin + padX, y: cursor.y - padY - textHeight, width: innerWidth, height: textHeight),
                    context: ctx
                )
                cursor.y -= (boxHeight + spaceAfter)

            case .horizontalRule:
                let spaceBefore: CGFloat = isFirstOnPage ? 4 : 10
                let spaceAfter: CGFloat = 12
                cursor.ensureVerticalSpace(spaceBefore + spaceAfter + 2)

                if cursor.y < contentTopY {
                    cursor.y -= spaceBefore
                }
                ctx.saveGState()
                ctx.setStrokeColor(accentColor.withAlphaComponent(0.75).cgColor)
                ctx.setLineWidth(0.9)
                ctx.move(to: CGPoint(x: leftMargin, y: cursor.y))
                ctx.addLine(to: CGPoint(x: leftMargin + contentWidth, y: cursor.y))
                ctx.strokePath()
                ctx.restoreGState()

                cursor.y -= spaceAfter

            case .table(let headers, let alignments, let rows):
                let spaceBefore: CGFloat = isFirstOnPage ? 0 : 6
                let spaceAfter: CGFloat = 14
                if cursor.y < contentTopY {
                    cursor.y -= spaceBefore
                }
                drawTable(
                    headers: headers,
                    alignments: alignments,
                    rows: rows,
                    regularFont: regularFont,
                    boldFont: boldFont,
                    italicFont: italicFont,
                    boldItalicFont: boldItalicFont,
                    codeFont: codeFont,
                    footnoteNumbers: footnoteNumbers,
                    cursor: cursor
                )
                cursor.y -= spaceAfter

            case .image(let imageURL, let caption):
                guard let image = NSImage(contentsOf: imageURL) else { break }
                let maxImgWidth = contentWidth * 0.88
                let maxImgHeight: CGFloat = 340
                let scale = min(1.0, min(maxImgWidth / max(1, image.size.width), maxImgHeight / max(1, image.size.height)))
                let imgWidth = round(image.size.width * scale)
                let imgHeight = round(image.size.height * scale)

                let capFont = makePDFFont(size: 9.5, weight: .regular, italic: true)
                let capStyle = NSMutableParagraphStyle()
                capStyle.alignment = .center
                let capAttr: NSAttributedString? = caption.isEmpty ? nil : NSAttributedString(
                    string: caption,
                    attributes: [.font: capFont, .foregroundColor: secondaryColor, .paragraphStyle: capStyle]
                )
                let capHeight = capAttr.map { measureTextHeight($0, width: contentWidth) + 5 } ?? 0
                let spaceBefore: CGFloat = isFirstOnPage ? 0 : 6
                let spaceAfter: CGFloat = 14
                let totalHeight = spaceBefore + imgHeight + capHeight + spaceAfter

                cursor.ensureVerticalSpace(totalHeight)
                if cursor.y < contentTopY {
                    cursor.y -= spaceBefore
                }

                let imgX = leftMargin + round((contentWidth - imgWidth) / 2)
                let imgRect = CGRect(x: imgX, y: cursor.y - imgHeight, width: imgWidth, height: imgHeight)

                var proposedRect = CGRect(origin: .zero, size: image.size)
                if let cgImg = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) {
                    ctx.saveGState()
                    ctx.interpolationQuality = .high
                    ctx.draw(cgImg, in: imgRect)
                    ctx.restoreGState()
                }
                cursor.y -= imgHeight

                if let capAttr {
                    let textH = capHeight - 5
                    cursor.y -= 5
                    drawText(capAttr, in: CGRect(x: leftMargin, y: cursor.y - textH, width: contentWidth, height: textH), context: ctx)
                    cursor.y -= textH
                }
                cursor.y -= spaceAfter

            case .footnotesSection(let items):
                guard !items.isEmpty else { break }
                let spaceBefore: CGFloat = isFirstOnPage ? 4 : 18
                cursor.ensureVerticalSpace(spaceBefore + 36)

                if cursor.y < contentTopY {
                    cursor.y -= spaceBefore
                }

                ctx.saveGState()
                ctx.setStrokeColor(accentColor.withAlphaComponent(0.75).cgColor)
                ctx.setLineWidth(0.8)
                ctx.move(to: CGPoint(x: leftMargin, y: cursor.y))
                ctx.addLine(to: CGPoint(x: leftMargin + (contentWidth * 0.35), y: cursor.y))
                ctx.strokePath()
                ctx.restoreGState()
                cursor.y -= 10

                let fnFont = makePDFFont(size: 9.5, weight: .regular)
                let fnBold = makePDFFont(size: 9.5, weight: .bold)
                let fnItalic = makePDFFont(size: 9.5, weight: .regular, italic: true)

                for item in items {
                    let numAttr = NSAttributedString(
                        string: "[\(item.number)]",
                        attributes: [.font: fnBold, .foregroundColor: accentColor]
                    )
                    let numWidth = ceil(numAttr.size().width) + 6
                    let textWidth = contentWidth - numWidth

                    let defAttr = makeStyledText(
                        item.text,
                        baseFont: fnFont,
                        boldFont: fnBold,
                        italicFont: fnItalic,
                        boldItalicFont: fnBold,
                        codeFont: fnFont,
                        baseColor: secondaryColor,
                        lineSpacing: 3,
                        footnoteNumbers: footnoteNumbers
                    )
                    let defHeight = measureTextHeight(defAttr, width: textWidth)
                    let numHeight = measureTextHeight(numAttr, width: numWidth)
                    cursor.ensureVerticalSpace(defHeight + 4)

                    drawText(numAttr, in: CGRect(x: leftMargin, y: cursor.y - numHeight, width: numWidth, height: numHeight), context: ctx)
                    drawText(defAttr, in: CGRect(x: leftMargin + numWidth, y: cursor.y - defHeight, width: textWidth, height: defHeight), context: ctx)
                    cursor.y -= (defHeight + 4)
                }
            }
        }

        if cursor.hasOpenPage {
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return stampPageNumbers(on: pdfData as Data)
    }

    private static func stampPageNumbers(on rawPDFData: Data) -> Data {
        guard let pdfDoc = PDFDocument(data: rawPDFData), pdfDoc.pageCount > 1 else {
            return rawPDFData
        }

        let totalPages = pdfDoc.pageCount
        let stampedData = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)

        guard let consumer = CGDataConsumer(data: stampedData),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return rawPDFData
        }

        let footerFont = makePDFFont(size: 9.0, weight: .regular)
        let footerStyle = NSMutableParagraphStyle()
        footerStyle.alignment = .center

        for pageIndex in 0..<totalPages {
            guard let page = pdfDoc.page(at: pageIndex) else { continue }
            ctx.beginPDFPage(nil)
            page.draw(with: .mediaBox, to: ctx)

            let label = "\(pageIndex + 1) / \(totalPages)"
            let attr = NSAttributedString(
                string: label,
                attributes: [
                    .font: footerFont,
                    .foregroundColor: secondaryColor,
                    .paragraphStyle: footerStyle
                ]
            )
            let footerRect = CGRect(
                x: leftMargin,
                y: bottomMargin * 0.42,
                width: contentWidth,
                height: 16
            )
            drawText(attr, in: footerRect, context: ctx)
            ctx.endPDFPage()
        }

        ctx.closePDF()
        return stampedData as Data
    }

    // MARK: - Dessin de tableau vectoriel

    private static func drawTable(
        headers: [String],
        alignments: [NSTextAlignment],
        rows: [[String]],
        regularFont: NSFont,
        boldFont: NSFont,
        italicFont: NSFont,
        boldItalicFont: NSFont,
        codeFont: NSFont,
        footnoteNumbers: [String: Int],
        cursor: PDFPageCursor
    ) {
        let ctx = cursor.context
        let colCount = max(1, headers.count)
        let colWidth = contentWidth / CGFloat(colCount)
        let cellPadX: CGFloat = 7
        let cellPadY: CGFloat = 5.5
        let innerCellWidth = max(20, colWidth - (cellPadX * 2))

        let allRows = [headers] + rows

        for (rowIdx, rowCells) in allRows.enumerated() {
            let isHeader = (rowIdx == 0)
            let rowFont = isHeader ? boldFont : regularFont

            var cellAttrStrings: [NSAttributedString] = []
            var maxCellTextHeight: CGFloat = 0

            for colIdx in 0..<colCount {
                let rawCell = colIdx < rowCells.count ? rowCells[colIdx] : ""
                let align = colIdx < alignments.count ? alignments[colIdx] : .left
                let cellAttr = makeStyledText(
                    rawCell,
                    baseFont: rowFont,
                    boldFont: boldFont,
                    italicFont: italicFont,
                    boldItalicFont: boldItalicFont,
                    codeFont: codeFont,
                    baseColor: inkColor,
                    lineSpacing: 2.5,
                    alignment: align,
                    footnoteNumbers: footnoteNumbers
                )
                let h = measureTextHeight(cellAttr, width: innerCellWidth)
                maxCellTextHeight = max(maxCellTextHeight, h)
                cellAttrStrings.append(cellAttr)
            }

            let rowHeight = max(20, maxCellTextHeight + (cellPadY * 2))

            if cursor.y - rowHeight < contentBottomY {
                cursor.beginNewPage()
            }

            let rowRect = CGRect(x: leftMargin, y: cursor.y - rowHeight, width: contentWidth, height: rowHeight)

            ctx.saveGState()
            if isHeader {
                ctx.setFillColor(tableHeaderFill.cgColor)
                ctx.fill(rowRect)
            } else if rowIdx % 2 == 0 {
                ctx.setFillColor(tableEvenRowFill.cgColor)
                ctx.fill(rowRect)
            }

            ctx.setStrokeColor(tableGridColor.cgColor)
            ctx.setLineWidth(0.5)
            ctx.stroke(rowRect)

            for colIdx in 1..<colCount {
                let divX = leftMargin + (colWidth * CGFloat(colIdx))
                ctx.move(to: CGPoint(x: divX, y: rowRect.minY))
                ctx.addLine(to: CGPoint(x: divX, y: rowRect.maxY))
            }
            ctx.strokePath()

            if isHeader {
                ctx.setStrokeColor(accentColor.cgColor)
                ctx.setLineWidth(1.2)
                ctx.move(to: CGPoint(x: rowRect.minX, y: rowRect.minY))
                ctx.addLine(to: CGPoint(x: rowRect.maxX, y: rowRect.minY))
                ctx.strokePath()
            }
            ctx.restoreGState()

            for colIdx in 0..<colCount {
                let cellX = leftMargin + (colWidth * CGFloat(colIdx)) + cellPadX
                let cellAttr = cellAttrStrings[colIdx]
                let cellTextHeight = measureTextHeight(cellAttr, width: innerCellWidth)
                let verticalOffset = (rowHeight - cellTextHeight) / 2
                drawText(
                    cellAttr,
                    in: CGRect(x: cellX, y: cursor.y - verticalOffset - cellTextHeight, width: innerCellWidth, height: cellTextHeight),
                    context: ctx
                )
            }

            cursor.y -= rowHeight
        }
    }

    // MARK: - Mesure et rendu CoreText

    private static func measureTextHeight(_ attr: NSAttributedString, width: CGFloat) -> CGFloat {
        guard attr.length > 0 else { return 0 }
        let framesetter = CTFramesetterCreateWithAttributedString(attr)
        let suggested = CTFramesetterSuggestFrameSizeWithConstraints(
            framesetter,
            CFRange(location: 0, length: attr.length),
            nil,
            CGSize(width: width, height: .greatestFiniteMagnitude),
            nil
        )
        return ceil(suggested.height) + 1
    }

    private static func drawText(_ attr: NSAttributedString, in rect: CGRect, context ctx: CGContext) {
        guard attr.length > 0 else { return }
        ctx.saveGState()
        ctx.textMatrix = .identity
        let path = CGPath(rect: rect, transform: nil)
        let framesetter = CTFramesetterCreateWithAttributedString(attr)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: attr.length), path, nil)
        CTFrameDraw(frame, ctx)
        ctx.restoreGState()
    }

    private static func drawPaginatedText(
        _ attr: NSAttributedString,
        x: CGFloat,
        width: CGFloat,
        spaceAfter: CGFloat,
        cursor: PDFPageCursor
    ) {
        guard attr.length > 0 else { return }
        let ctx = cursor.context
        let framesetter = CTFramesetterCreateWithAttributedString(attr)
        var currentIndex = 0
        let totalLength = attr.length

        while currentIndex < totalLength {
            let availableHeight = cursor.y - contentBottomY
            if availableHeight < 20 {
                cursor.beginNewPage()
                continue
            }

            let rect = CGRect(x: x, y: contentBottomY, width: width, height: availableHeight)
            let path = CGPath(rect: rect, transform: nil)
            let frame = CTFramesetterCreateFrame(
                framesetter,
                CFRange(location: currentIndex, length: totalLength - currentIndex),
                path,
                nil
            )
            let visibleRange = CTFrameGetVisibleStringRange(frame)
            guard visibleRange.length > 0 else {
                cursor.beginNewPage()
                continue
            }

            ctx.saveGState()
            ctx.textMatrix = .identity
            CTFrameDraw(frame, ctx)
            ctx.restoreGState()

            let slice = attr.attributedSubstring(from: NSRange(location: visibleRange.location, length: visibleRange.length))
            let usedHeight = measureTextHeight(slice, width: width)
            cursor.y -= usedHeight
            currentIndex += visibleRange.length

            if currentIndex < totalLength {
                cursor.beginNewPage()
            }
        }

        cursor.y -= spaceAfter
    }

    // MARK: - Formatage inline

    private static func makeStyledText(
        _ raw: String,
        baseFont: NSFont,
        boldFont: NSFont,
        italicFont: NSFont,
        boldItalicFont: NSFont,
        codeFont: NSFont,
        baseColor: NSColor,
        lineSpacing: CGFloat,
        alignment: NSTextAlignment = .left,
        footnoteNumbers: [String: Int]
    ) -> NSAttributedString {
        let pStyle = NSMutableParagraphStyle()
        pStyle.lineSpacing = lineSpacing
        pStyle.alignment = alignment
        pStyle.lineBreakMode = .byWordWrapping

        let baseAttrs: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: baseColor,
            .paragraphStyle: pStyle
        ]
        let attr = NSMutableAttributedString(string: raw, attributes: baseAttrs)

        func applyPattern(
            _ pattern: String,
            handler: (NSTextCheckingResult, NSMutableAttributedString) -> Void
        ) {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
            let matches = regex.matches(in: attr.string, range: NSRange(location: 0, length: attr.length))
            for match in matches.reversed() {
                handler(match, attr)
            }
        }

        // Liens [texte](url)
        applyPattern(#"(?<!!)\[([^\]]+)\]\(([^)\s]+)\)"#) { match, mutable in
            let label = (mutable.string as NSString).substring(with: match.range(at: 1))
            let linkAttrs: [NSAttributedString.Key: Any] = [
                .font: baseFont,
                .foregroundColor: accentColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .paragraphStyle: pStyle
            ]
            mutable.replaceCharacters(in: match.range, with: NSAttributedString(string: label, attributes: linkAttrs))
        }

        // Notes de bas de page [^id]
        applyPattern(#"\[\^([^\]]+)\]"#) { match, mutable in
            let id = (mutable.string as NSString).substring(with: match.range(at: 1))
            let num = footnoteNumbers[id] ?? 1
            let supFont = makePDFFont(size: max(8.0, baseFont.pointSize - 2), weight: .bold)
            let refAttr = NSAttributedString(
                string: "[\(num)]",
                attributes: [
                    .font: supFont,
                    .foregroundColor: accentColor,
                    .baselineOffset: 3,
                    .paragraphStyle: pStyle
                ]
            )
            mutable.replaceCharacters(in: match.range, with: refAttr)
        }

        // Gras-italique (***texte***)
        applyPattern(#"(?<!\*|_)(\*\*\*|___)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s)\1(?!\*|_)"#) { match, mutable in
            let inner = (mutable.string as NSString).substring(with: match.range(at: 2))
            mutable.replaceCharacters(
                in: match.range,
                with: NSAttributedString(string: inner, attributes: [.font: boldItalicFont, .foregroundColor: baseColor, .paragraphStyle: pStyle])
            )
        }

        // Gras (**texte**)
        applyPattern(#"\*\*([^\*\n]+?)\*\*"#) { match, mutable in
            let inner = (mutable.string as NSString).substring(with: match.range(at: 1))
            mutable.replaceCharacters(
                in: match.range,
                with: NSAttributedString(string: inner, attributes: [.font: boldFont, .foregroundColor: baseColor, .paragraphStyle: pStyle])
            )
        }

        // Italique (*texte* ou _texte_)
        applyPattern(#"(?<!\*|_)(\*|_)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s)\1(?!\*|_)"#) { match, mutable in
            let inner = (mutable.string as NSString).substring(with: match.range(at: 2))
            mutable.replaceCharacters(
                in: match.range,
                with: NSAttributedString(string: inner, attributes: [.font: italicFont, .foregroundColor: baseColor, .paragraphStyle: pStyle])
            )
        }

        // Biffé (~~texte~~)
        applyPattern(#"~~([^~\n]+?)~~"#) { match, mutable in
            let inner = (mutable.string as NSString).substring(with: match.range(at: 1))
            mutable.replaceCharacters(
                in: match.range,
                with: NSAttributedString(
                    string: inner,
                    attributes: [
                        .font: baseFont,
                        .foregroundColor: secondaryColor,
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                        .paragraphStyle: pStyle
                    ]
                )
            )
        }

        // Souligné (~texte~)
        applyPattern(#"(?<!~)~(?!~|\s)([^~\n]+?)(?<!~|\s)~(?!~)"#) { match, mutable in
            let inner = (mutable.string as NSString).substring(with: match.range(at: 1))
            mutable.replaceCharacters(
                in: match.range,
                with: NSAttributedString(
                    string: inner,
                    attributes: [
                        .font: baseFont,
                        .foregroundColor: baseColor,
                        .underlineStyle: NSUnderlineStyle.single.rawValue,
                        .paragraphStyle: pStyle
                    ]
                )
            )
        }

        // Surlignage (==texte==)
        applyPattern(#"==([^=\n]+?)=="#) { match, mutable in
            let inner = (mutable.string as NSString).substring(with: match.range(at: 1))
            mutable.replaceCharacters(
                in: match.range,
                with: NSAttributedString(
                    string: inner,
                    attributes: [
                        .font: baseFont,
                        .foregroundColor: inkColor,
                        .backgroundColor: highlightFill,
                        .paragraphStyle: pStyle
                    ]
                )
            )
        }

        // Code inline (`code`)
        applyPattern(#"(?<!`)`([^`\n]+)`(?!`)"#) { match, mutable in
            let inner = (mutable.string as NSString).substring(with: match.range(at: 1))
            mutable.replaceCharacters(
                in: match.range,
                with: NSAttributedString(
                    string: inner,
                    attributes: [
                        .font: codeFont,
                        .foregroundColor: accentColor,
                        .backgroundColor: inlineCodeFill,
                        .paragraphStyle: pStyle
                    ]
                )
            )
        }

        return attr
    }

    // MARK: - Analyseur de blocs Markdown

    private static func computeIndentLevel(from rawIndent: String) -> Int {
        let columns = rawIndent.reduce(0) { $0 + ($1 == "\t" ? 2 : 1) }
        return max(0, columns / 2)
    }

    private static func parseElements(
        from markdown: String,
        sourceFileURL: URL?
    ) -> (elements: [DocumentElement], footnoteNumbers: [String: Int]) {
        let cleaned = ValentineMarkdownHTMLConverter.stripCommentsOutsideCode(in: markdown)
            .replacingOccurrences(of: "<<", with: "«")
            .replacingOccurrences(of: ">>", with: "»")
        let lines = cleaned.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")

        var definedOrder: [String] = []
        var footnoteDefinitions: [String: String] = [:]
        var bodyLines: [String] = []

        var inCodeFence = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                inCodeFence.toggle()
                bodyLines.append(line)
                continue
            }
            if !inCodeFence,
               let fnMatch = footnoteDefRegex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
                let ns = line as NSString
                let id = ns.substring(with: fnMatch.range(at: 1))
                let content = ns.substring(with: fnMatch.range(at: 2))
                if footnoteDefinitions[id] == nil {
                    definedOrder.append(id)
                }
                footnoteDefinitions[id] = content
                continue
            }
            bodyLines.append(line)
        }

        var elements: [DocumentElement] = []
        var index = 0

        while index < bodyLines.count {
            let line = bodyLines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let nsLine = line as NSString
            let lineRange = NSRange(location: 0, length: nsLine.length)

            if trimmed.isEmpty {
                index += 1
                continue
            }

            if trimmed.hasPrefix("```") {
                var codeLines: [String] = []
                index += 1
                while index < bodyLines.count {
                    let current = bodyLines[index]
                    if current.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        index += 1
                        break
                    }
                    codeLines.append(current)
                    index += 1
                }
                elements.append(.codeBlock(code: codeLines.joined(separator: "\n")))
                continue
            }

            if index + 1 < bodyLines.count,
               let alignments = parseTableSeparator(bodyLines[index + 1]),
               let headerCells = parseTableRow(line, expectedColumns: alignments.count) {
                var bodyRows: [[String]] = []
                index += 2
                while index < bodyLines.count {
                    let candidate = bodyLines[index]
                    let candTrimmed = candidate.trimmingCharacters(in: .whitespaces)
                    guard !candTrimmed.isEmpty,
                          candTrimmed.contains("|"),
                          let cells = parseTableRow(candidate, expectedColumns: alignments.count) else {
                        break
                    }
                    bodyRows.append(cells)
                    index += 1
                }
                elements.append(.table(headers: headerCells, alignments: alignments, rows: bodyRows))
                continue
            }

            if let imgMatch = imageLineRegex.firstMatch(in: line, range: lineRange) {
                let alt = nsLine.substring(with: imgMatch.range(at: 1))
                let rawPath = nsLine.substring(with: imgMatch.range(at: 2))
                if let resolvedURL = resolveImageURL(rawPath, relativeTo: sourceFileURL) {
                    elements.append(.image(url: resolvedURL, caption: alt))
                }
                index += 1
                continue
            }

            if hrRegex.firstMatch(in: line, range: lineRange) != nil {
                elements.append(.horizontalRule)
                index += 1
                continue
            }

            if let hMatch = headingRegex.firstMatch(in: line, range: lineRange) {
                let level = hMatch.range(at: 1).length
                let titleRaw = nsLine.substring(with: hMatch.range(at: 2))
                elements.append(.heading(level: level, text: titleRaw))
                index += 1
                continue
            }

            if blockquoteRegex.firstMatch(in: line, range: lineRange) != nil {
                var quoteLines: [String] = []
                while index < bodyLines.count {
                    let cand = bodyLines[index]
                    let nsCand = cand as NSString
                    guard let qMatch = blockquoteRegex.firstMatch(in: cand, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    quoteLines.append(nsCand.substring(with: qMatch.range(at: 1)))
                    index += 1
                }
                elements.append(.blockquote(text: quoteLines.joined(separator: " ")))
                continue
            }

            if taskRegex.firstMatch(in: line, range: lineRange) != nil {
                while index < bodyLines.count {
                    let cand = bodyLines[index]
                    let nsCand = cand as NSString
                    guard let tMatch = taskRegex.firstMatch(in: cand, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    let level = computeIndentLevel(from: nsCand.substring(with: tMatch.range(at: 1)))
                    let state = nsCand.substring(with: tMatch.range(at: 2))
                    let body = nsCand.substring(with: tMatch.range(at: 3))
                    elements.append(.taskItem(indentLevel: level, isChecked: state == "x" || state == "X", text: body))
                    index += 1
                }
                continue
            }

            if bulletRegex.firstMatch(in: line, range: lineRange) != nil {
                while index < bodyLines.count {
                    let cand = bodyLines[index]
                    let nsCand = cand as NSString
                    guard let bMatch = bulletRegex.firstMatch(in: cand, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    let level = computeIndentLevel(from: nsCand.substring(with: bMatch.range(at: 1)))
                    let body = nsCand.substring(with: bMatch.range(at: 2))
                    elements.append(.bulletItem(indentLevel: level, text: body))
                    index += 1
                }
                continue
            }

            if numberedRegex.firstMatch(in: line, range: lineRange) != nil {
                while index < bodyLines.count {
                    let cand = bodyLines[index]
                    let nsCand = cand as NSString
                    guard let nMatch = numberedRegex.firstMatch(in: cand, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    let level = computeIndentLevel(from: nsCand.substring(with: nMatch.range(at: 1)))
                    let marker = nsCand.substring(with: nMatch.range(at: 2))
                    let body = nsCand.substring(with: nMatch.range(at: 3))
                    elements.append(.numberedItem(indentLevel: level, marker: marker, text: body))
                    index += 1
                }
                continue
            }

            var paragraphLines: [String] = []
                        while index < bodyLines.count {
                            let candidate = bodyLines[index]
                            let candTrimmed = candidate.trimmingCharacters(in: .whitespaces)
                            if candTrimmed.isEmpty || startsSpecialBlock(candidate, nextLine: index + 1 < bodyLines.count ? bodyLines[index + 1] : nil) {
                                break
                            }
                            paragraphLines.append(candTrimmed)
                            index += 1
                        }
                        elements.append(.paragraph(text: paragraphLines.joined(separator: "\n")))
        }

        let fullText = bodyLines.joined(separator: "\n")
        let fullNS = fullText as NSString
        var orderedFootnoteIDs: [String] = []
        footnoteRefRegex.enumerateMatches(in: fullText, range: NSRange(location: 0, length: fullNS.length)) { match, _, _ in
            guard let match else { return }
            let id = fullNS.substring(with: match.range(at: 1))
            if !orderedFootnoteIDs.contains(id) {
                orderedFootnoteIDs.append(id)
            }
        }
        for id in definedOrder where !orderedFootnoteIDs.contains(id) {
            orderedFootnoteIDs.append(id)
        }

        var footnoteNumbers: [String: Int] = [:]
        for (idx, id) in orderedFootnoteIDs.enumerated() {
            footnoteNumbers[id] = idx + 1
        }

        if !orderedFootnoteIDs.isEmpty {
            let items: [(number: Int, text: String)] = orderedFootnoteIDs.enumerated().map { idx, id in
                (number: idx + 1, text: footnoteDefinitions[id] ?? "")
            }
            elements.append(.footnotesSection(items: items))
        }

        return (elements, footnoteNumbers)
    }

    private static func startsSpecialBlock(_ line: String, nextLine: String?) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("```") { return true }
        let ns = line as NSString
        let range = NSRange(location: 0, length: ns.length)
        if headingRegex.firstMatch(in: line, range: range) != nil { return true }
        if hrRegex.firstMatch(in: line, range: range) != nil { return true }
        if taskRegex.firstMatch(in: line, range: range) != nil { return true }
        if bulletRegex.firstMatch(in: line, range: range) != nil { return true }
        if numberedRegex.firstMatch(in: line, range: range) != nil { return true }
        if blockquoteRegex.firstMatch(in: line, range: range) != nil { return true }
        if imageLineRegex.firstMatch(in: line, range: range) != nil { return true }
        if let nextLine, let sep = parseTableSeparator(nextLine), parseTableRow(line, expectedColumns: sep.count) != nil {
            return true
        }
        return false
    }

    private static func parseTableSeparator(_ line: String) -> [NSTextAlignment]? {
        var trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("|") else { return nil }
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        let cells = trimmed.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        guard cells.count >= 2,
              cells.allSatisfy({ separatorCellRegex.firstMatch(in: $0, range: NSRange(location: 0, length: ($0 as NSString).length)) != nil }) else {
            return nil
        }
        return cells.map { cell in
            if cell.hasPrefix(":") && cell.hasSuffix(":") { return .center }
            if cell.hasSuffix(":") { return .right }
            return .left
        }
    }

    private static func parseTableRow(_ line: String, expectedColumns: Int) -> [String]? {
        var trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("|") else { return nil }
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        let cells = trimmed.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        guard cells.count == expectedColumns else { return nil }
        return cells
    }

    private static func resolveImageURL(_ rawPath: String, relativeTo sourceFileURL: URL?) -> URL? {
        let decodedPath = rawPath.removingPercentEncoding ?? rawPath
        if decodedPath.hasPrefix("/") {
            return URL(fileURLWithPath: decodedPath)
        }
        if let baseDir = sourceFileURL?.deletingLastPathComponent() {
            return baseDir.appendingPathComponent(decodedPath)
        }
        return nil
    }
}
