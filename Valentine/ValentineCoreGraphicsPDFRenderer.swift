import AppKit
import CoreGraphics
import CoreText
import ImageIO
import PDFKit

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
    private static let quoteStepIndent: CGFloat = 14.0

    // Palette éditoriale Valentine (impression A4)
    private static let accentColor = ValentinePalette.Print.accentNS
    private static let inkColor = ValentinePalette.Print.inkNS
    private static let secondaryColor = ValentinePalette.Print.secondaryNS
    private static let codeFillColor = ValentinePalette.Print.codeFillNS
    private static let codeBorderColor = ValentinePalette.Print.codeBorderNS
    private static let inlineCodeFill = ValentinePalette.Print.inlineCodeFillNS
    private static let highlightFill = ValentinePalette.Print.highlightFillNS
    private static let tableHeaderFill = ValentinePalette.Print.tableHeaderFillNS
    private static let tableEvenRowFill = ValentinePalette.Print.tableEvenRowFillNS
    private static let tableGridColor = ValentinePalette.Print.tableGridNS

    // Regex inline pré-compilées
    private static let inlineLinkRegex = try! NSRegularExpression(pattern: #"(?<!!)\[([^\]]+)\]\(([^)\s]+)\)"#)
    private static let inlineFootnoteRegex = try! NSRegularExpression(pattern: #"\[\^([^\]]+)\]"#)
    private static let inlineBoldItalicRegex = try! NSRegularExpression(pattern: #"(?<!\*|_)(\*\*\*|___)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s)\1(?!\*|_)"#)
    private static let inlineBoldRegex = try! NSRegularExpression(pattern: #"\*\*([^\*\n]+?)\*\*"#)
    private static let inlineItalicRegex = try! NSRegularExpression(pattern: #"(?<!\*|_)(\*|_)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s)\1(?!\*|_)"#)
    private static let inlineStrikeRegex = try! NSRegularExpression(pattern: #"~~([^~\n]+?)~~"#)
    private static let inlineUnderlineRegex = try! NSRegularExpression(pattern: #"(?<!~)~(?!~|\s)([^~\n]+?)(?<!~|\s)~(?!~)"#)
    private static let inlineHighlightRegex = try! NSRegularExpression(pattern: #"==([^=\n]+?)=="#)
    private static let inlineTagRegex = try! NSRegularExpression(
        pattern: #"(?:^|(?<=[\s(\[«]))#(?:[\p{L}\p{N}_-]*\p{L}[\p{L}\p{N}_-]*(?:/[\p{L}\p{N}_-]+)*|\d{1,4}(?:/\d{1,4})+)"#
    )
    private static let htmlKbdRegex = try! NSRegularExpression(pattern: #"<kbd>([^<\n]+)</kbd>"#, options: [.caseInsensitive])
    private static let htmlMarkRegex = try! NSRegularExpression(pattern: #"<mark>([^<\n]+)</mark>"#, options: [.caseInsensitive])
    private static let htmlSubRegex = try! NSRegularExpression(pattern: #"<sub>([^<\n]+)</sub>"#, options: [.caseInsensitive])
    private static let htmlSupRegex = try! NSRegularExpression(pattern: #"<sup>([^<\n]+)</sup>"#, options: [.caseInsensitive])
    private static let htmlDelRegex = try! NSRegularExpression(pattern: #"<(?:del|s)>([^<\n]+)</(?:del|s)>"#, options: [.caseInsensitive])
    private static let htmlUnderlineRegex = try! NSRegularExpression(pattern: #"<(?:u|ins)>([^<\n]+)</(?:u|ins)>"#, options: [.caseInsensitive])
    private static let htmlBrRegex = try! NSRegularExpression(pattern: #"<br\s*/?>"#, options: [.caseInsensitive])
    private static let htmlCommentRegex = try! NSRegularExpression(pattern: #"<!--[\s\S]*?-->"#)
    private static let htmlResidualTagRegex = try! NSRegularExpression(pattern: #"</?[a-zA-Z][a-zA-Z0-9-]*(?:\s+[^<>]*)?/?>"#)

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
    
    private static func makePDFHeadingFont(
        size: CGFloat,
        weight: NSFont.Weight = .bold,
        italic: Bool = false,
        snapshot: ValentineTypographySnapshot
    ) -> NSFont {
        snapshot.headingFont(size: size, weight: weight, italic: italic)
    }

    private static func quoteMetrics(for depth: Int) -> (clampedDepth: Int, leftX: CGFloat, availableWidth: CGFloat) {
        let clamped = max(0, min(depth, 6))
        guard clamped > 0 else {
            return (0, leftMargin, contentWidth)
        }
        let inset = CGFloat(clamped) * quoteStepIndent + 2
        return (clamped, leftMargin + inset, max(60, contentWidth - inset))
    }

    private static func drawQuoteBars(depth: Int, topY: CGFloat, bottomY: CGFloat, in ctx: CGContext) {
        let clamped = max(0, min(depth, 6))
        guard clamped > 0, topY > bottomY else { return }
        ctx.saveGState()
        for level in 0..<clamped {
            let alpha = max(0.35, 1.0 - (CGFloat(level) * 0.18))
            ctx.setFillColor(accentColor.withAlphaComponent(alpha).cgColor)
            let barX = leftMargin + 4 + (CGFloat(level) * quoteStepIndent)
            ctx.fill(CGRect(x: barX, y: bottomY, width: 2.0, height: topY - bottomY))
        }
        ctx.restoreGState()
    }

    static func render(
        markdown: String,
        documentTitle: String,
        sourceFileURL: URL?
    ) throws -> Data {
        let parsed = ValentinePDFMarkdownParser.parseElements(from: markdown, sourceFileURL: sourceFileURL)
        let elements = parsed.elements
        let footnoteNumbers = parsed.footnoteNumbers
        let typographySnapshot = ValentineTypographySettings.shared.snapshot
        let bodyHyphenation: Float = typographySnapshot.isHyphenationEnabled ? 0.92 : 0.0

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
        let codeFont = ValentineFontFamily.ptMono.makeFont(size: 9.5, weight: .regular)

        let cursor = ValentinePDFPageCursor(
            context: ctx,
            mediaBox: mediaBox,
            topY: contentTopY,
            bottomY: contentBottomY
        )
        cursor.beginNewPage()
        
        let pdfCharWidth = ("0" as NSString).size(withAttributes: [.font: regularFont]).width

        for (index, element) in elements.enumerated() {
            let isFirstOnPage = (cursor.y == contentTopY)

            switch element {
            case .heading(let level, let rawText, let quoteDepth):
                let q = quoteMetrics(for: quoteDepth)
                let sizes: [Int: CGFloat] = [
                    1: 27.5,
                    2: 22.0,
                    3: 19.25,
                    4: 16.5,
                    5: 13.75,
                    6: 12.5
                ]
                let hSize = sizes[level] ?? 11.0
                let hWeight: NSFont.Weight = level <= 4 ? .bold : .regular
                let hFont = makePDFHeadingFont(size: hSize, weight: hWeight, italic: false, snapshot: typographySnapshot)
                let hItalic = makePDFHeadingFont(size: hSize, weight: hWeight, italic: true, snapshot: typographySnapshot)
                let hColor = level >= 5 ? secondaryColor : inkColor

                let spaceBefore: CGFloat = isFirstOnPage ? 0 : (quoteDepth > 0 ? 8 : (level <= 2 ? 16 : 12))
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
                let textHeight = measureTextHeight(attr, width: q.availableWidth)
                cursor.ensureVerticalSpace(spaceBefore + textHeight + spaceAfter + 28)

                if cursor.y < contentTopY {
                    cursor.y -= spaceBefore
                }
                let topY = cursor.y
                drawText(attr, in: CGRect(x: q.leftX, y: cursor.y - textHeight, width: q.availableWidth, height: textHeight), context: ctx)
                cursor.y -= (textHeight + spaceAfter)
                if quoteDepth > 0 {
                    drawQuoteBars(depth: quoteDepth, topY: topY, bottomY: cursor.y + (spaceAfter * 0.4), in: ctx)
                }

            case .summaryHeading(let rawText, let quoteDepth):
                let q = quoteMetrics(for: quoteDepth)
                let spaceBefore: CGFloat = isFirstOnPage ? 0 : 8
                let spaceAfter: CGFloat = 5
                let attr = makeStyledText(
                    "▸ " + rawText,
                    baseFont: boldFont,
                    boldFont: boldFont,
                    italicFont: boldItalicFont,
                    boldItalicFont: boldItalicFont,
                    codeFont: codeFont,
                    baseColor: inkColor,
                    lineSpacing: 3.5,
                    footnoteNumbers: footnoteNumbers
                )
                let textHeight = measureTextHeight(attr, width: q.availableWidth)
                cursor.ensureVerticalSpace(spaceBefore + textHeight + spaceAfter + 16)
                if cursor.y < contentTopY {
                    cursor.y -= spaceBefore
                }
                let topY = cursor.y
                drawText(attr, in: CGRect(x: q.leftX, y: cursor.y - textHeight, width: q.availableWidth, height: textHeight), context: ctx)
                cursor.y -= (textHeight + spaceAfter)
                if quoteDepth > 0 {
                    drawQuoteBars(depth: quoteDepth, topY: topY, bottomY: cursor.y, in: ctx)
                }

            case .paragraph(let rawText, let quoteDepth):
                let q = quoteMetrics(for: quoteDepth)
                let indentCharacters = ValentineTypographySettings.shared.firstLineIndentCharacters
                let firstLineIndent: CGFloat = quoteDepth == 0
                    ? round(pdfCharWidth * CGFloat(indentCharacters))
                    : 0
                let attr = makeStyledText(
                    rawText,
                    baseFont: quoteDepth > 0 ? italicFont : regularFont,
                    boldFont: quoteDepth > 0 ? boldItalicFont : boldFont,
                    italicFont: italicFont,
                    boldItalicFont: boldItalicFont,
                    codeFont: codeFont,
                    baseColor: quoteDepth > 0 ? secondaryColor : inkColor,
                    lineSpacing: 4.5,
                    firstLineIndent: firstLineIndent,
                    hyphenationFactor: bodyHyphenation,
                    footnoteNumbers: footnoteNumbers
                )
                drawPaginatedText(
                    attr,
                    x: q.leftX,
                    width: q.availableWidth,
                    spaceAfter: 10,
                    quoteDepth: quoteDepth,
                    cursor: cursor
                )

            case .definitionItem(let term, let definitions, let quoteDepth):
                let q = quoteMetrics(for: quoteDepth)
                let termAttr = makeStyledText(
                    term,
                    baseFont: boldFont,
                    boldFont: boldFont,
                    italicFont: boldItalicFont,
                    boldItalicFont: boldItalicFont,
                    codeFont: codeFont,
                    baseColor: inkColor,
                    lineSpacing: 3.5,
                    footnoteNumbers: footnoteNumbers
                )
                let termHeight = measureTextHeight(termAttr, width: q.availableWidth)
                let defIndent: CGFloat = 18
                let defWidth = max(60, q.availableWidth - defIndent)

                cursor.ensureVerticalSpace(termHeight + 22)
                let topY = cursor.y
                drawText(termAttr, in: CGRect(x: q.leftX, y: cursor.y - termHeight, width: q.availableWidth, height: termHeight), context: ctx)
                cursor.y -= (termHeight + 3)
                if quoteDepth > 0 {
                    drawQuoteBars(depth: quoteDepth, topY: topY, bottomY: cursor.y, in: ctx)
                }

                for (defIdx, defRaw) in definitions.enumerated() {
                    let defAttr = makeStyledText(
                        defRaw,
                        baseFont: regularFont,
                        boldFont: boldFont,
                        italicFont: italicFont,
                        boldItalicFont: boldItalicFont,
                        codeFont: codeFont,
                        baseColor: secondaryColor,
                        lineSpacing: 4,
                        hyphenationFactor: bodyHyphenation,
                        footnoteNumbers: footnoteNumbers
                    )
                    let isLastDef = (defIdx == definitions.count - 1)
                    drawPaginatedText(
                        defAttr,
                        x: q.leftX + defIndent,
                        width: defWidth,
                        spaceAfter: isLastDef ? 9 : 4,
                        quoteDepth: quoteDepth,
                        cursor: cursor
                    )
                }

            case .taskItem(let indentLevel, let isChecked, let rawText, let quoteDepth):
                let q = quoteMetrics(for: quoteDepth)
                let levelOffset = CGFloat(min(indentLevel, 6)) * 16
                let baseX = q.leftX + levelOffset
                let textIndent: CGFloat = 20
                let itemWidth = max(60, q.availableWidth - levelOffset - textIndent)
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
                let topY = cursor.y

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
                if quoteDepth > 0 {
                    drawQuoteBars(depth: quoteDepth, topY: topY, bottomY: cursor.y, in: ctx)
                }

            case .bulletItem(let indentLevel, let rawText, let quoteDepth):
                let q = quoteMetrics(for: quoteDepth)
                let levelOffset = CGFloat(min(indentLevel, 6)) * 16
                let baseX = q.leftX + levelOffset
                let textIndent: CGFloat = 18
                let itemWidth = max(60, q.availableWidth - levelOffset - textIndent)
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
                let topY = cursor.y

                let bulletRadius: CGFloat = 2.1
                let firstLineCenterY = cursor.y - (regularFont.ascender * 0.62)
                let bulletRect = CGRect(
                    x: baseX + 5,
                    y: firstLineCenterY - bulletRadius,
                    width: bulletRadius * 2,
                    height: bulletRadius * 2
                )

                ctx.saveGState()
                switch indentLevel {
                case 0:
                    ctx.setFillColor(accentColor.cgColor)
                    ctx.fillEllipse(in: bulletRect)
                case 1:
                    ctx.setFillColor(accentColor.cgColor)
                    ctx.fill(bulletRect)
                case 2:
                    ctx.setStrokeColor(accentColor.cgColor)
                    ctx.setLineWidth(0.9)
                    ctx.strokeEllipse(in: bulletRect)
                default:
                    ctx.setStrokeColor(accentColor.cgColor)
                    ctx.setLineWidth(1.1)
                    ctx.move(to: CGPoint(x: bulletRect.minX - 1, y: bulletRect.midY))
                    ctx.addLine(to: CGPoint(x: bulletRect.maxX + 1, y: bulletRect.midY))
                    ctx.strokePath()
                }
                ctx.restoreGState()

                drawText(attr, in: CGRect(x: baseX + textIndent, y: cursor.y - textHeight, width: itemWidth, height: textHeight), context: ctx)
                cursor.y -= (textHeight + spaceAfter)
                if quoteDepth > 0 {
                    drawQuoteBars(depth: quoteDepth, topY: topY, bottomY: cursor.y, in: ctx)
                }

            case .numberedItem(let indentLevel, let marker, let rawText, let quoteDepth):
                let q = quoteMetrics(for: quoteDepth)
                let levelOffset = CGFloat(min(indentLevel, 6)) * 16
                let baseX = q.leftX + levelOffset
                let markerAttr = NSAttributedString(
                    string: marker,
                    attributes: [.font: boldFont, .foregroundColor: accentColor]
                )
                let markerWidth = ceil(markerAttr.size().width) + 7
                let textIndent = max(22, markerWidth + 4)
                let itemWidth = max(60, q.availableWidth - levelOffset - textIndent)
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
                let topY = cursor.y

                drawText(markerAttr, in: CGRect(x: baseX + 2, y: cursor.y - markerHeight, width: markerWidth, height: markerHeight), context: ctx)
                drawText(attr, in: CGRect(x: baseX + textIndent, y: cursor.y - textHeight, width: itemWidth, height: textHeight), context: ctx)
                cursor.y -= (textHeight + spaceAfter)
                if quoteDepth > 0 {
                    drawQuoteBars(depth: quoteDepth, topY: topY, bottomY: cursor.y, in: ctx)
                }

            case .codeBlock(let code, let quoteDepth):
                let q = quoteMetrics(for: quoteDepth)
                let padX: CGFloat = 12
                let padY: CGFloat = 10
                let spaceBefore: CGFloat = isFirstOnPage ? 0 : 4
                let spaceAfter: CGFloat = 12

                let pStyle = NSMutableParagraphStyle()
                pStyle.lineSpacing = 3
                pStyle.hyphenationFactor = 0.0
                let codeAttr = NSAttributedString(
                    string: code.isEmpty ? " " : code,
                    attributes: [
                        .font: codeFont,
                        .foregroundColor: inkColor,
                        .paragraphStyle: pStyle
                    ]
                )
                let innerWidth = max(40, q.availableWidth - (padX * 2))
                let textHeight = measureTextHeight(codeAttr, width: innerWidth)
                let boxHeight = textHeight + (padY * 2)

                cursor.ensureVerticalSpace(spaceBefore + boxHeight + spaceAfter)
                if cursor.y < contentTopY {
                    cursor.y -= spaceBefore
                }
                let topY = cursor.y

                let boxRect = CGRect(x: q.leftX, y: cursor.y - boxHeight, width: q.availableWidth, height: boxHeight)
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
                    in: CGRect(x: q.leftX + padX, y: cursor.y - padY - textHeight, width: innerWidth, height: textHeight),
                    context: ctx
                )
                cursor.y -= (boxHeight + spaceAfter)
                if quoteDepth > 0 {
                    drawQuoteBars(depth: quoteDepth, topY: topY, bottomY: cursor.y + (spaceAfter * 0.4), in: ctx)
                }

            case .horizontalRule(let quoteDepth):
                let q = quoteMetrics(for: quoteDepth)
                let spaceBefore: CGFloat = isFirstOnPage ? 4 : 10
                let spaceAfter: CGFloat = 12
                cursor.ensureVerticalSpace(spaceBefore + spaceAfter + 2)

                if cursor.y < contentTopY {
                    cursor.y -= spaceBefore
                }
                let topY = cursor.y
                ctx.saveGState()
                ctx.setStrokeColor(accentColor.withAlphaComponent(0.75).cgColor)
                ctx.setLineWidth(0.9)
                ctx.move(to: CGPoint(x: q.leftX, y: cursor.y))
                ctx.addLine(to: CGPoint(x: q.leftX + q.availableWidth, y: cursor.y))
                ctx.strokePath()
                ctx.restoreGState()

                cursor.y -= spaceAfter
                if quoteDepth > 0 {
                    drawQuoteBars(depth: quoteDepth, topY: topY, bottomY: cursor.y, in: ctx)
                }

            case .table(let headers, let alignments, let rows, let quoteDepth):
                let q = quoteMetrics(for: quoteDepth)
                let spaceBefore: CGFloat = isFirstOnPage ? 0 : 6
                let spaceAfter: CGFloat = 14
                if cursor.y < contentTopY {
                    cursor.y -= spaceBefore
                }
                drawTable(
                    headers: headers,
                    alignments: alignments,
                    rows: rows,
                    tableLeftX: q.leftX,
                    tableWidth: q.availableWidth,
                    quoteDepth: quoteDepth,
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
                guard let cgImg = loadUnCachedCGImage(at: imageURL) else { break }
                let naturalWidth = CGFloat(cgImg.width)
                let naturalHeight = CGFloat(cgImg.height)
                guard naturalWidth > 0, naturalHeight > 0 else { break }

                let maxImgWidth = contentWidth * 0.88
                let maxImgHeight: CGFloat = 340
                let scale = min(1.0, min(maxImgWidth / naturalWidth, maxImgHeight / naturalHeight))
                let imgWidth = round(naturalWidth * scale)
                let imgHeight = round(naturalHeight * scale)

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

                ctx.saveGState()
                ctx.interpolationQuality = .high
                ctx.draw(cgImg, in: imgRect)
                ctx.restoreGState()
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

    private static func loadUnCachedCGImage(at url: URL) -> CGImage? {
        let options: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary) else {
            return nil
        }
        return CGImageSourceCreateImageAtIndex(source, 0, options as CFDictionary)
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
        tableLeftX: CGFloat,
        tableWidth: CGFloat,
        quoteDepth: Int,
        regularFont: NSFont,
        boldFont: NSFont,
        italicFont: NSFont,
        boldItalicFont: NSFont,
        codeFont: NSFont,
        footnoteNumbers: [String: Int],
        cursor: ValentinePDFPageCursor
    ) {
        let ctx = cursor.context
        let colCount = max(1, headers.count)
        let colWidth = tableWidth / CGFloat(colCount)
        let cellPadX: CGFloat = 7
        let cellPadY: CGFloat = 5.5
        let innerCellWidth = max(20, colWidth - (cellPadX * 2))

        let allRows = [headers] + rows

        for (rowIdx, rowCells) in allRows.enumerated() {
            let isHeader = (rowIdx == 0)
            let rowFont = isHeader ? boldFont : regularFont

            var measuredCells: [(attr: NSAttributedString, height: CGFloat)] = []
            measuredCells.reserveCapacity(colCount)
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
                measuredCells.append((attr: cellAttr, height: h))
            }

            let rowHeight = max(20, maxCellTextHeight + (cellPadY * 2))

            if cursor.y - rowHeight < contentBottomY {
                cursor.beginNewPage()
            }

            let topY = cursor.y
            let rowRect = CGRect(x: tableLeftX, y: cursor.y - rowHeight, width: tableWidth, height: rowHeight)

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
                let divX = tableLeftX + (colWidth * CGFloat(colIdx))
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
                let cellX = tableLeftX + (colWidth * CGFloat(colIdx)) + cellPadX
                let cell = measuredCells[colIdx]
                let verticalOffset = (rowHeight - cell.height) / 2
                drawText(
                    cell.attr,
                    in: CGRect(x: cellX, y: cursor.y - verticalOffset - cell.height, width: innerCellWidth, height: cell.height),
                    context: ctx
                )
            }

            cursor.y -= rowHeight
            if quoteDepth > 0 {
                drawQuoteBars(depth: quoteDepth, topY: topY, bottomY: cursor.y, in: ctx)
            }
        }
    }

    // MARK: - Mesure et rendu CoreText

    private static func measureTextHeight(_ attr: NSAttributedString, width: CGFloat) -> CGFloat {
            guard attr.length > 0 else { return 0 }
            let textStorage = NSTextStorage(attributedString: attr)
            let layoutManager = NSLayoutManager()
            let textContainer = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
            textContainer.lineFragmentPadding = 0
            layoutManager.addTextContainer(textContainer)
            textStorage.addLayoutManager(layoutManager)

            layoutManager.ensureLayout(for: textContainer)
            let used = layoutManager.usedRect(for: textContainer)
            return ceil(used.height) + 1
        }
    private static func drawText(_ attr: NSAttributedString, in rect: CGRect, context ctx: CGContext) {
        drawAttributedTextWithAppKit(attr, in: rect, context: ctx)
    }
    

    private static func drawPaginatedText(
            _ attr: NSAttributedString,
            x: CGFloat,
            width: CGFloat,
            spaceAfter: CGFloat,
            quoteDepth: Int = 0,
            cursor: ValentinePDFPageCursor
        ) {
            guard attr.length > 0 else { return }
            let ctx = cursor.context
            let textStorage = NSTextStorage(attributedString: attr)
            let layoutManager = NSLayoutManager()
            textStorage.addLayoutManager(layoutManager)

            var currentGlyphIndex = 0
            let totalGlyphs = layoutManager.numberOfGlyphs

            while currentGlyphIndex < totalGlyphs {
                let availableHeight = cursor.y - contentBottomY
                if availableHeight < 20 {
                    cursor.beginNewPage()
                    continue
                }

                let textContainer = NSTextContainer(size: CGSize(width: width, height: availableHeight))
                textContainer.lineFragmentPadding = 0
                layoutManager.addTextContainer(textContainer)

                let glyphRange = layoutManager.glyphRange(for: textContainer)
                guard glyphRange.length > 0 else {
                    cursor.beginNewPage()
                    continue
                }

                let topY = cursor.y
                let usedRect = layoutManager.usedRect(for: textContainer)
                let usedHeight = ceil(usedRect.height) + 1

                ctx.saveGState()
                ctx.translateBy(x: x, y: cursor.y)
                ctx.scaleBy(x: 1.0, y: -1.0)

                let nsContext = NSGraphicsContext(cgContext: ctx, flipped: true)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = nsContext

                layoutManager.drawBackground(forGlyphRange: glyphRange, at: .zero)
                layoutManager.drawGlyphs(forGlyphRange: glyphRange, at: .zero)

                NSGraphicsContext.restoreGraphicsState()
                ctx.restoreGState()

                cursor.y -= usedHeight
                currentGlyphIndex = NSMaxRange(glyphRange)

                let isLastChunk = (currentGlyphIndex >= totalGlyphs)
                if quoteDepth > 0 {
                    let barBottom = isLastChunk ? (cursor.y - (spaceAfter * 0.4)) : cursor.y
                    drawQuoteBars(depth: quoteDepth, topY: topY, bottomY: barBottom, in: ctx)
                }

                if !isLastChunk {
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
            firstLineIndent: CGFloat = 0,
            alignment: NSTextAlignment = .left,
            hyphenationFactor: Float = 0.0,
            footnoteNumbers: [String: Int]
        ) -> NSAttributedString {
            let pStyle = NSMutableParagraphStyle()
            pStyle.lineSpacing = lineSpacing
            pStyle.firstLineHeadIndent = firstLineIndent
            pStyle.alignment = alignment
            pStyle.lineBreakMode = .byWordWrapping
            pStyle.hyphenationFactor = hyphenationFactor

            let baseAttrs: [NSAttributedString.Key: Any] = [
                .font: baseFont,
                .foregroundColor: baseColor,
                .paragraphStyle: pStyle
            ]

            guard !raw.isEmpty else {
                return NSAttributedString(string: "", attributes: baseAttrs)
            }

            var protectedTokens: [NSAttributedString] = []
            let tokenizedText = NSMutableString()
            let nsRaw = raw as NSString
            let length = nsRaw.length
            var idx = 0
            var inCode = false
            var codeFenceLen = 0
            let codeBuffer = NSMutableString()

            while idx < length {
                let ch = nsRaw.character(at: idx)

                if ch == 96 { // '`'
                    var run = 1
                    while idx + run < length && nsRaw.character(at: idx + run) == 96 {
                        run += 1
                    }
                    if !inCode {
                        let remaining = nsRaw.substring(from: idx + run)
                        if remaining.contains(String(repeating: "`", count: run)) {
                            inCode = true
                            codeFenceLen = run
                            codeBuffer.setString("")
                            idx += run
                            continue
                        }
                    } else if run == codeFenceLen {
                        inCode = false
                        codeFenceLen = 0
                        let codeAttr = NSAttributedString(
                            string: codeBuffer as String,
                            attributes: [
                                .font: codeFont,
                                .foregroundColor: accentColor,
                                .backgroundColor: inlineCodeFill,
                                .paragraphStyle: pStyle
                            ]
                        )
                        let tokenIndex = protectedTokens.count
                        protectedTokens.append(codeAttr)
                        tokenizedText.append("\u{E000}\(tokenIndex)\u{E001}")
                        idx += run
                        continue
                    }
                }

                if inCode {
                    codeBuffer.appendFormat("%C", ch)
                    idx += 1
                    continue
                }

                if ch == 92 && idx + 1 < length { // '\'
                    let nextCh = nsRaw.character(at: idx + 1)
                    if isASCIIPunctuation(nextCh) {
                        let escapedAttr = NSAttributedString(
                            string: String(format: "%C", nextCh),
                            attributes: baseAttrs
                        )
                        let tokenIndex = protectedTokens.count
                        protectedTokens.append(escapedAttr)
                        tokenizedText.append("\u{E000}\(tokenIndex)\u{E001}")
                        idx += 2
                        continue
                    }
                }

                tokenizedText.appendFormat("%C", ch)
                idx += 1
            }

            if inCode {
                tokenizedText.append(String(repeating: "`", count: codeFenceLen))
                tokenizedText.append(codeBuffer as String)
            }

            let workingText = tokenizedText as String
            let attr = NSMutableAttributedString(string: workingText, attributes: baseAttrs)

            func applyRegex(
                _ regex: NSRegularExpression,
                handler: (NSTextCheckingResult, NSMutableAttributedString) -> Void
            ) {
                let matches = regex.matches(in: attr.string, range: NSRange(location: 0, length: attr.length))
                for match in matches.reversed() {
                    handler(match, attr)
                }
            }

            if workingText.contains("<") {
                let smallSubSupFont = makePDFFont(size: max(7.5, baseFont.pointSize - 3), weight: .regular)

                applyRegex(htmlCommentRegex) { match, mutable in
                    mutable.replaceCharacters(in: match.range, with: "")
                }

                applyRegex(htmlBrRegex) { match, mutable in
                    mutable.replaceCharacters(in: match.range, with: NSAttributedString(string: "\n", attributes: baseAttrs))
                }

                applyRegex(htmlKbdRegex) { match, mutable in
                    let inner = (mutable.string as NSString).substring(with: match.range(at: 1))
                    mutable.replaceCharacters(
                        in: match.range,
                        with: NSAttributedString(
                            string: " \(inner) ",
                            attributes: [
                                .font: codeFont,
                                .foregroundColor: inkColor,
                                .backgroundColor: inlineCodeFill,
                                .paragraphStyle: pStyle
                            ]
                        )
                    )
                }

                applyRegex(htmlMarkRegex) { match, mutable in
                    let inner = NSMutableAttributedString(attributedString: mutable.attributedSubstring(from: match.range(at: 1)))
                    inner.addAttributes([
                        .foregroundColor: inkColor,
                        .backgroundColor: highlightFill
                    ], range: NSRange(location: 0, length: inner.length))
                    mutable.replaceCharacters(in: match.range, with: inner)
                }

                applyRegex(htmlSubRegex) { match, mutable in
                    let inner = NSMutableAttributedString(attributedString: mutable.attributedSubstring(from: match.range(at: 1)))
                    inner.addAttributes([
                        .font: smallSubSupFont,
                        .baselineOffset: -2.5
                    ], range: NSRange(location: 0, length: inner.length))
                    mutable.replaceCharacters(in: match.range, with: inner)
                }

                applyRegex(htmlSupRegex) { match, mutable in
                    let inner = NSMutableAttributedString(attributedString: mutable.attributedSubstring(from: match.range(at: 1)))
                    inner.addAttributes([
                        .font: smallSubSupFont,
                        .baselineOffset: 3.5
                    ], range: NSRange(location: 0, length: inner.length))
                    mutable.replaceCharacters(in: match.range, with: inner)
                }

                applyRegex(htmlDelRegex) { match, mutable in
                    let inner = NSMutableAttributedString(attributedString: mutable.attributedSubstring(from: match.range(at: 1)))
                    inner.addAttributes([
                        .foregroundColor: secondaryColor,
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue
                    ], range: NSRange(location: 0, length: inner.length))
                    mutable.replaceCharacters(in: match.range, with: inner)
                }

                applyRegex(htmlUnderlineRegex) { match, mutable in
                    let inner = NSMutableAttributedString(attributedString: mutable.attributedSubstring(from: match.range(at: 1)))
                    inner.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: 0, length: inner.length))
                    mutable.replaceCharacters(in: match.range, with: inner)
                }

                applyRegex(htmlResidualTagRegex) { match, mutable in
                    mutable.replaceCharacters(in: match.range, with: "")
                }
            }

            if workingText.contains("](") {
                applyRegex(inlineLinkRegex) { match, mutable in
                    let labelSub = mutable.attributedSubstring(from: match.range(at: 1))
                    let styledLabel = NSMutableAttributedString(attributedString: labelSub)
                    styledLabel.addAttributes([
                        .foregroundColor: accentColor,
                        .underlineStyle: NSUnderlineStyle.single.rawValue
                    ], range: NSRange(location: 0, length: styledLabel.length))
                    mutable.replaceCharacters(in: match.range, with: styledLabel)
                }
            }

            if workingText.contains("[^") {
                applyRegex(inlineFootnoteRegex) { match, mutable in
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
            }

            if workingText.contains("***") || workingText.contains("___") {
                applyRegex(inlineBoldItalicRegex) { match, mutable in
                    let inner = NSMutableAttributedString(attributedString: mutable.attributedSubstring(from: match.range(at: 2)))
                    inner.addAttribute(.font, value: boldItalicFont, range: NSRange(location: 0, length: inner.length))
                    mutable.replaceCharacters(in: match.range, with: inner)
                }
            }

            if workingText.contains("**") {
                applyRegex(inlineBoldRegex) { match, mutable in
                    let inner = NSMutableAttributedString(attributedString: mutable.attributedSubstring(from: match.range(at: 1)))
                    inner.addAttribute(.font, value: boldFont, range: NSRange(location: 0, length: inner.length))
                    mutable.replaceCharacters(in: match.range, with: inner)
                }
            }

            if workingText.contains("*") || workingText.contains("_") {
                applyRegex(inlineItalicRegex) { match, mutable in
                    let inner = NSMutableAttributedString(attributedString: mutable.attributedSubstring(from: match.range(at: 2)))
                    inner.addAttribute(.font, value: italicFont, range: NSRange(location: 0, length: inner.length))
                    mutable.replaceCharacters(in: match.range, with: inner)
                }
            }

            if workingText.contains("~~") {
                applyRegex(inlineStrikeRegex) { match, mutable in
                    let inner = NSMutableAttributedString(attributedString: mutable.attributedSubstring(from: match.range(at: 1)))
                    inner.addAttributes([
                        .foregroundColor: secondaryColor,
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue
                    ], range: NSRange(location: 0, length: inner.length))
                    mutable.replaceCharacters(in: match.range, with: inner)
                }
            }

            if workingText.contains("~") {
                applyRegex(inlineUnderlineRegex) { match, mutable in
                    let inner = NSMutableAttributedString(attributedString: mutable.attributedSubstring(from: match.range(at: 1)))
                    inner.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: 0, length: inner.length))
                    mutable.replaceCharacters(in: match.range, with: inner)
                }
            }

            if workingText.contains("==") {
                applyRegex(inlineHighlightRegex) { match, mutable in
                    let inner = NSMutableAttributedString(attributedString: mutable.attributedSubstring(from: match.range(at: 1)))
                    inner.addAttributes([
                        .foregroundColor: inkColor,
                        .backgroundColor: highlightFill
                    ], range: NSRange(location: 0, length: inner.length))
                    mutable.replaceCharacters(in: match.range, with: inner)
                }
            }

            if workingText.contains("#") {
                applyRegex(inlineTagRegex) { match, mutable in
                    let rawTag = (mutable.string as NSString).substring(with: match.range)
                    guard rawTag.hasPrefix("#"), match.range.length > 1 else { return }
                    let hashRange = NSRange(location: match.range.location, length: 1)
                    mutable.replaceCharacters(in: hashRange, with: "")
                }
            }

            for (tokenIndex, replacement) in protectedTokens.enumerated() {
                let token = "\u{E000}\(tokenIndex)\u{E001}"
                while true {
                    let range = (attr.string as NSString).range(of: token)
                    guard range.location != NSNotFound else { break }

                    let surroundingAttrs = attr.attributes(at: range.location, effectiveRange: nil)
                    let finalReplacement = NSMutableAttributedString(attributedString: replacement)
                    let isCodeToken = (replacement.attribute(.font, at: 0, effectiveRange: nil) as? NSFont) == codeFont

                    if !isCodeToken {
                        finalReplacement.addAttributes(surroundingAttrs, range: NSRange(location: 0, length: finalReplacement.length))
                    }
                    attr.replaceCharacters(in: range, with: finalReplacement)
                }
            }

            return attr
        }

    private static func isASCIIPunctuation(_ ch: unichar) -> Bool {
        return (ch >= 33 && ch <= 47) ||
               (ch >= 58 && ch <= 64) ||
               (ch >= 91 && ch <= 96) ||
               (ch >= 123 && ch <= 126)
    }
    
    private static func drawAttributedTextWithAppKit(
        _ attr: NSAttributedString,
        in rect: CGRect,
        context ctx: CGContext
    ) {
        guard attr.length > 0 else { return }

        let textStorage = NSTextStorage(attributedString: attr)
        let layoutManager = NSLayoutManager()
        let textContainer = NSTextContainer(size: CGSize(width: rect.width, height: rect.height))
        textContainer.lineFragmentPadding = 0
        layoutManager.addTextContainer(textContainer)
        textStorage.addLayoutManager(layoutManager)

        layoutManager.ensureLayout(for: textContainer)
        let glyphRange = layoutManager.glyphRange(for: textContainer)

        ctx.saveGState()
        // Le CGContext PDF a l'origine en bas à gauche : on retourne le repère Y pour AppKit
        ctx.translateBy(x: rect.origin.x, y: rect.origin.y + rect.height)
        ctx.scaleBy(x: 1.0, y: -1.0)

        let nsContext = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsContext

        layoutManager.drawBackground(forGlyphRange: glyphRange, at: .zero)
        layoutManager.drawGlyphs(forGlyphRange: glyphRange, at: .zero)

        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()
    }
}
