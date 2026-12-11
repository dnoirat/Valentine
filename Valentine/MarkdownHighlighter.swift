import AppKit

extension NSAttributedString.Key {
    static let valentineTag = NSAttributedString.Key("valentineTag")
}

final class MarkdownHighlighter {
    private static let headingRegex = try! NSRegularExpression(
        pattern: #"^([ \t]*(?:>[ \t]*)*)(#{1,6})([ \t]+)(.*)$"#,
        options: [.anchorsMatchLines]
    )
    private static let hrRegex = try! NSRegularExpression(
        pattern: #"^[ \t]*(?:>[ \t]*)*(?:-(?:\s*-){3,}|([*_])(?:\s*\1){2,})[ \t]*$"#,
        options: [.anchorsMatchLines]
    )
    private static let bulletListRegex = try! NSRegularExpression(
        pattern: #"^([ \t]*(?:>[ \t]*)*)([ \t]*)([-*+])([ \t]+)(.*)$"#,
        options: [.anchorsMatchLines]
    )
    private static let taskListRegex = try! NSRegularExpression(
        pattern: #"^([ \t]*(?:>[ \t]*)*)([ \t]*)([-*+][ \t]+)(\[([ xX])\])([ \t]+)(.*)$"#,
        options: [.anchorsMatchLines]
    )
    private static let numberedListRegex = try! NSRegularExpression(
        pattern: #"^([ \t]*(?:>[ \t]*)*)([ \t]*)(\d+\.)([ \t]+)(.*)$"#,
        options: [.anchorsMatchLines]
    )
    private static let blockquoteRegex = try! NSRegularExpression(
        pattern: #"^[ \t]*((?:>[ \t]*)+)(.*)$"#,
        options: [.anchorsMatchLines]
    )
    private static let quotedFenceRegex = try! NSRegularExpression(
        pattern: #"^[ \t]*((?:>[ \t]*)+)(`{3,}|~{3,})(.*)$"#,
        options: [.anchorsMatchLines]
    )
    private static let tildeFenceRegex = try! NSRegularExpression(
        pattern: #"^[ \t]*(~{3,})(.*)$"#,
        options: [.anchorsMatchLines]
    )
    private static let footnoteDefRegex = try! NSRegularExpression(pattern: #"^(\[\^[^\]]+\]:)(.*)$"#, options: [.anchorsMatchLines])
    private static let footnoteRefRegex = try! NSRegularExpression(pattern: #"(?<!\\)(\[\^[^\]]+\])(?!:)"#, options: [.anchorsMatchLines])
    private static let definitionLineRegex = try! NSRegularExpression(pattern: #"^(:[ \t]+)(.*)$"#, options: [.anchorsMatchLines])
    private static let linkRegex = try! NSRegularExpression(pattern: #"(?<!!|\\)(\[)([^\]]+)(\]\()([^)\s]+)(\))"#, options: [.anchorsMatchLines])
    private static let highlightRegex = try! NSRegularExpression(pattern: #"(?<!\\)(==)([^=\n]+?)(?<!\\)(==)"#, options: [.anchorsMatchLines])
    private static let strikethroughRegex = try! NSRegularExpression(pattern: #"(?<!\\)(~~)([^~\n]+?)(?<!\\)(~~)"#, options: [.anchorsMatchLines])
    private static let underlineRegex = try! NSRegularExpression(pattern: #"(?<!~|\\)(~)(?!~|\s)([^~\n]+?)(?<!~|\s|\\)(~)(?!~)"#, options: [.anchorsMatchLines])
    private static let boldItalicRegex = try! NSRegularExpression(pattern: #"(?<!\*|_|\\)(\*\*\*|___)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s|\\)(\1)(?!\*|_)"#, options: [.anchorsMatchLines])
    private static let boldRegex = try! NSRegularExpression(pattern: #"(?<!\\)(\*\*)([^\*\n]+?)(?<!\\)(\*\*)"#, options: [.anchorsMatchLines])
    private static let italicRegex = try! NSRegularExpression(pattern: #"(?<!\*|_|\\)(\*|_)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s|\\)(\1)(?!\*|_)"#, options: [.anchorsMatchLines])
    private static let inlineCodeRegex = try! NSRegularExpression(pattern: #"(?<!`|\\)`([^`\n]+)`(?!`)"#, options: [.anchorsMatchLines])
    private static let commentRegex = try! NSRegularExpression(pattern: #"(%%)([\s\S]+?)(%%)"#, options: [.anchorsMatchLines])
    private static let htmlCommentRegex = try! NSRegularExpression(pattern: #"<!--[\s\S]*?-->"#, options: [.anchorsMatchLines])
    private static let htmlBlockContainerLineRegex = try! NSRegularExpression(
        pattern: #"^[ \t]*</?(?:details|summary|div|section|aside|figure|figcaption)\b[^>]*>[ \t]*$"#,
        options: [.anchorsMatchLines, .caseInsensitive]
    )
    private static let htmlSummaryRegex = try! NSRegularExpression(
        pattern: #"(<summary\b[^>]*>)([\s\S]*?)(</summary>)"#,
        options: [.anchorsMatchLines, .caseInsensitive]
    )
    private static let htmlTagRegex = try! NSRegularExpression(pattern: #"</?[a-zA-Z][a-zA-Z0-9-]*(?:\s+[^<>]*)?/?>"#, options: [.anchorsMatchLines])
    private static let htmlKbdRegex = try! NSRegularExpression(pattern: #"(<kbd>)([^<\n]+)(</kbd>)"#, options: [.anchorsMatchLines, .caseInsensitive])
    private static let htmlMarkRegex = try! NSRegularExpression(pattern: #"(<mark>)([^<\n]+)(</mark>)"#, options: [.anchorsMatchLines, .caseInsensitive])
    private static let htmlSubRegex = try! NSRegularExpression(pattern: #"(<sub>)([^<\n]+)(</sub>)"#, options: [.anchorsMatchLines, .caseInsensitive])
    private static let htmlSupRegex = try! NSRegularExpression(pattern: #"(<sup>)([^<\n]+)(</sup>)"#, options: [.anchorsMatchLines, .caseInsensitive])
    private static let htmlDelRegex = try! NSRegularExpression(pattern: #"(<(?:del|s)>)([^<\n]+)(</(?:del|s)>)"#, options: [.anchorsMatchLines, .caseInsensitive])
    private static let htmlUnderlineRegex = try! NSRegularExpression(pattern: #"(<(?:u|ins)>)([^<\n]+)(</(?:u|ins)>)"#, options: [.anchorsMatchLines, .caseInsensitive])
    private static let inlineTagRegex = try! NSRegularExpression(
            pattern: #"(?:^|(?<=[\s(\[«]))#(?=[\p{L}\p{N}_/-]*\p{L})[\p{L}\p{N}_-]+(?:/[\p{L}\p{N}_-]+)*"#
        )

    private var typography: ValentineTypographySnapshot
    private var baseFont: NSFont
    private var boldFont: NSFont
    private var italicFont: NSFont
    private var boldItalicFont: NSFont
    private var monoInlineFont: NSFont
    private var footnoteRefFont: NSFont
    private var subSupFont: NSFont
    private var headingFonts: [Int: NSFont]
    private var headingParagraphStyles: [Int: NSParagraphStyle]
    private var firstLineHeadingParagraphStyles: [Int: NSParagraphStyle]
    private var bulletListStyleCache: [String: NSParagraphStyle] = [:]
    private var blockquoteStyleCache: [Int: NSParagraphStyle] = [:]
    private var baseCharWidth: CGFloat
    private var defaultParagraphStyle: NSParagraphStyle
    private var flatParagraphStyle: NSParagraphStyle
    private var definitionParagraphStyle: NSParagraphStyle
    private var codeBlockParagraphStyle: NSParagraphStyle

    private var textColor: NSColor
    private var syntaxColor: NSColor
    private var secondaryColor: NSColor
    private var codeFillColor: NSColor
    private var accentColor: NSColor
    private var highlightFillColor: NSColor
    private var highlightTextColor: NSColor
    private let hiddenMarkerFont = NSFont.systemFont(ofSize: 0.01)

    // Cache structurel pour éviter de re-scanner le document entier lors d'un simple déplacement de curseur
    private struct StructuralScanCache {
        let text: String
        let columnWidth: CGFloat
        let documentURL: URL?
        let codeBlockRanges: [NSRange]
        let quotedCodeBlockRanges: [(range: NSRange, depth: Int)]
        let tables: [MarkdownTableBlock]
        let images: [ValentineRenderedImage]
        let scannedHeadings: [HeadingRenderer.ScannedHeading]
        let headingIndexByLocation: [Int: Int]
    }
    private var structuralCache: StructuralScanCache?

    init(typography: ValentineTypographySnapshot = .default) {
        self.typography = typography
        let initialBaseFont = typography.fontFamily.makeFont(size: typography.fontSize, weight: .regular)
        let initialHeadingFonts = Self.buildHeadingFonts(for: typography)
        self.baseFont = initialBaseFont
        self.boldFont = typography.fontFamily.makeFont(size: typography.fontSize, weight: .bold)
        self.italicFont = typography.fontFamily.makeFont(size: typography.fontSize, weight: .regular, italic: true)
        self.boldItalicFont = typography.fontFamily.makeFont(size: typography.fontSize, weight: .bold, italic: true)
        self.monoInlineFont = NSFont.monospacedSystemFont(ofSize: max(11, typography.fontSize - 1.5), weight: .regular)
        self.footnoteRefFont = typography.fontFamily.makeFont(size: max(11, typography.fontSize - 2), weight: .bold)
        self.subSupFont = typography.fontFamily.makeFont(size: max(10, typography.fontSize - 3), weight: .regular)
        self.headingFonts = initialHeadingFonts
        let builtHeadingStyles = Self.buildHeadingParagraphStyles(for: typography, headingFonts: initialHeadingFonts)
        self.headingParagraphStyles = builtHeadingStyles.regular
        self.firstLineHeadingParagraphStyles = builtHeadingStyles.firstLine
        self.baseCharWidth = ("0" as NSString).size(withAttributes: [.font: initialBaseFont]).width
        self.defaultParagraphStyle = Self.buildParagraphStyle(
            lineSpacing: typography.lineSpacing,
            paragraphSpacing: typography.paragraphSpacing,
            firstLineIndent: typography.firstLineIndentPoints
        )
        self.flatParagraphStyle = Self.buildParagraphStyle(
            lineSpacing: typography.lineSpacing,
            paragraphSpacing: typography.paragraphSpacing
        )
        self.definitionParagraphStyle = Self.buildParagraphStyle(
            lineSpacing: typography.lineSpacing,
            paragraphSpacing: typography.paragraphSpacing * 0.6,
            headIndent: 20
        )
        self.codeBlockParagraphStyle = Self.buildParagraphStyle(lineSpacing: typography.lineSpacing, headIndent: 16, tailIndent: -16)
        self.textColor = typography.textColor
        self.syntaxColor = typography.syntaxColor
        self.secondaryColor = typography.secondaryTextColor
        self.codeFillColor = typography.codeFillColor
        self.accentColor = typography.accentColor
        self.highlightFillColor = typography.highlightFillColor
        self.highlightTextColor = typography.highlightTextColor
    }

    @discardableResult
    func updateTypography(_ newTypography: ValentineTypographySnapshot) -> Bool {
        guard newTypography != typography else { return false }
        typography = newTypography
        structuralCache = nil
        bulletListStyleCache.removeAll()
        blockquoteStyleCache.removeAll()

        baseFont = newTypography.fontFamily.makeFont(size: newTypography.fontSize, weight: .regular)
        boldFont = newTypography.fontFamily.makeFont(size: newTypography.fontSize, weight: .bold)
        italicFont = newTypography.fontFamily.makeFont(size: newTypography.fontSize, weight: .regular, italic: true)
        boldItalicFont = newTypography.fontFamily.makeFont(size: newTypography.fontSize, weight: .bold, italic: true)
        monoInlineFont = NSFont.monospacedSystemFont(ofSize: max(11, newTypography.fontSize - 1.5), weight: .regular)
        footnoteRefFont = newTypography.fontFamily.makeFont(size: max(11, newTypography.fontSize - 2), weight: .bold)
        subSupFont = newTypography.fontFamily.makeFont(size: max(10, newTypography.fontSize - 3), weight: .regular)
        headingFonts = Self.buildHeadingFonts(for: newTypography)
        let builtHeadingStyles = Self.buildHeadingParagraphStyles(for: newTypography, headingFonts: headingFonts)
        headingParagraphStyles = builtHeadingStyles.regular
        firstLineHeadingParagraphStyles = builtHeadingStyles.firstLine
        baseCharWidth = ("0" as NSString).size(withAttributes: [.font: baseFont]).width

        defaultParagraphStyle = Self.buildParagraphStyle(
            lineSpacing: newTypography.lineSpacing,
            paragraphSpacing: newTypography.paragraphSpacing,
            firstLineIndent: newTypography.firstLineIndentPoints
        )
        flatParagraphStyle = Self.buildParagraphStyle(
            lineSpacing: newTypography.lineSpacing,
            paragraphSpacing: newTypography.paragraphSpacing
        )
        definitionParagraphStyle = Self.buildParagraphStyle(
            lineSpacing: newTypography.lineSpacing,
            paragraphSpacing: newTypography.paragraphSpacing * 0.6,
            headIndent: 20
        )
        codeBlockParagraphStyle = Self.buildParagraphStyle(lineSpacing: newTypography.lineSpacing, headIndent: 16, tailIndent: -16)
        textColor = newTypography.textColor
        syntaxColor = newTypography.syntaxColor
        secondaryColor = newTypography.secondaryTextColor
        codeFillColor = newTypography.codeFillColor
        accentColor = newTypography.accentColor
        highlightFillColor = newTypography.highlightFillColor
        highlightTextColor = newTypography.highlightTextColor
        return true
    }

    func highlight(
        _ textStorage: NSTextStorage,
        editedRange: NSRange? = nil,
        selectedRange: NSRange? = nil,
        editorColumnWidth: CGFloat? = nil,
        documentURL: URL? = nil,
        in textView: NSTextView? = nil,
        onAsyncImageReady: (() -> Void)? = nil
    ) {
        let fullLength = textStorage.length
        let fullRange = NSRange(location: 0, length: fullLength)
        guard fullLength > 0 else {
            structuralCache = nil
            return
        }

        let text = textStorage.string
        let nsText = text as NSString
        let effectiveColumnWidth = editorColumnWidth ?? typography.maxColumnWidth

        let structure = resolveStructuralScan(
            for: text,
            nsText: nsText,
            effectiveColumnWidth: effectiveColumnWidth,
            documentURL: documentURL,
            onAsyncImageReady: onAsyncImageReady
        )

        let codeBlockRanges = structure.codeBlockRanges
        let quotedCodeBlockRanges = structure.quotedCodeBlockRanges
        let tables = structure.tables
        let images = structure.images
        let scannedHeadings = structure.scannedHeadings
        let headingIndexByLocation = structure.headingIndexByLocation

        let hasComments = text.contains("%%")
        var allCommentMatches: [NSTextCheckingResult]?
        if hasComments {
            allCommentMatches = Self.commentRegex.matches(in: text, options: [], range: fullRange)
        }

        let targetRange: NSRange
        if let editedRange, fullLength > 2_000 {
            let contextStart = max(0, editedRange.location - 400)
            let contextEnd = min(fullLength, NSMaxRange(editedRange) + 400)
            var expanded = nsText.lineRange(for: NSRange(location: contextStart, length: contextEnd - contextStart))
            if NSMaxRange(expanded) < fullLength {
                let nextLine = nsText.lineRange(for: NSRange(location: NSMaxRange(expanded), length: 0))
                expanded = NSUnionRange(expanded, nextLine)
            }

            for blockRange in codeBlockRanges where rangesOverlapOrTouch(blockRange, expanded) {
                expanded = NSUnionRange(expanded, blockRange)
            }
            for item in quotedCodeBlockRanges where rangesOverlapOrTouch(item.range, expanded) {
                expanded = NSUnionRange(expanded, item.range)
            }
            for table in tables where rangesOverlapOrTouch(table.fullRange, expanded) {
                expanded = NSUnionRange(expanded, table.fullRange)
            }
            for image in images where rangesOverlapOrTouch(image.lineRange, expanded) {
                expanded = NSUnionRange(expanded, image.lineRange)
            }
            if nsText.substring(with: expanded).contains("#") {
                expanded = NSUnionRange(expanded, NSRange(location: expanded.location, length: fullLength - expanded.location))
            }
            if let textView, !scannedHeadings.isEmpty {
                for (idx, item) in scannedHeadings.enumerated() where HeadingRenderer.isHeadingCollapsed(at: item.lineRange.location, in: textView) {
                    let foldRange = HeadingRenderer.foldableContentRange(forHeadingAt: idx, in: scannedHeadings, textLength: nsText.length)
                    let sectionRange = NSUnionRange(item.lineRange, foldRange)
                    if NSIntersectionRange(expanded, sectionRange).length > 0 || expanded.location <= NSMaxRange(sectionRange) {
                        expanded = NSUnionRange(expanded, sectionRange)
                    }
                }
            }

            if let commentMatches = allCommentMatches {
                for match in commentMatches where rangesOverlapOrTouch(match.range, expanded) {
                    expanded = NSUnionRange(expanded, match.range)
                }
            }

            let clampedStart = max(0, min(expanded.location, fullLength))
            let clampedEnd = max(clampedStart, min(NSMaxRange(expanded), fullLength))
            targetRange = nsText.lineRange(for: NSRange(location: clampedStart, length: clampedEnd - clampedStart))
        } else {
            targetRange = fullRange
        }

        textStorage.beginEditing()

        // 1. Style de base sur la plage cible
        textStorage.setAttributes([
            .font: baseFont,
            .foregroundColor: textColor,
            .paragraphStyle: defaultParagraphStyle,
            .strikethroughStyle: 0,
            .underlineStyle: 0,
            .baselineOffset: 0,
            .valentineCodeBlock: false,
            .valentineBlockquote: 0,
            .valentineHorizontalRule: false
        ], range: targetRange)
        textStorage.removeAttribute(.link, range: targetRange)
        textStorage.removeAttribute(.attachment, range: targetRange)
        textStorage.removeAttribute(.backgroundColor, range: targetRange)
        textStorage.removeAttribute(.valentineTable, range: targetRange)
        textStorage.removeAttribute(.valentineImage, range: targetRange)
        textStorage.removeAttribute(.valentineHeading, range: targetRange)
        textStorage.removeAttribute(.valentineFolded, range: targetRange)
        textStorage.removeAttribute(.valentineTag, range: targetRange)

        // 2. Blocs de code clôturés (``` ... ``` et ~~~ ... ~~~)
                for blockRange in codeBlockRanges {
                    let intersection = NSIntersectionRange(blockRange, targetRange)
                    guard intersection.length > 0 else { continue }
                    textStorage.addAttributes([
                        .font: baseFont,
                        .foregroundColor: secondaryColor,
                        .paragraphStyle: codeBlockParagraphStyle,
                        .strikethroughStyle: 0,
                        .underlineStyle: 0,
                        .valentineCodeBlock: true
                    ], range: intersection)

                    let openLineRange = nsText.lineRange(for: NSRange(location: blockRange.location, length: 0))
                    let closeAnchor = max(blockRange.location, NSMaxRange(blockRange) - 1)
                    let closeLineRange = nsText.lineRange(for: NSRange(location: closeAnchor, length: 0))

                    let openVisible = NSIntersectionRange(openLineRange, targetRange)
                    if openVisible.length > 0 {
                        textStorage.addAttributes([
                            .font: monoInlineFont,
                            .foregroundColor: syntaxColor
                        ], range: openVisible)
                    }

                    if closeLineRange.location > openLineRange.location {
                        let closeVisible = NSIntersectionRange(closeLineRange, targetRange)
                        if closeVisible.length > 0 {
                            textStorage.addAttributes([
                                .font: monoInlineFont,
                                .foregroundColor: syntaxColor
                            ], range: closeVisible)
                        }
                    }

                    // Coloration syntaxique du corps du bloc (entre openLineRange et closeLineRange)
                    let bodyStart = NSMaxRange(openLineRange)
                    let bodyEnd = closeLineRange.location > openLineRange.location ? closeLineRange.location : NSMaxRange(blockRange)
                    if bodyEnd > bodyStart {
                        let bodyRange = NSIntersectionRange(NSRange(location: bodyStart, length: bodyEnd - bodyStart), targetRange)
                        if bodyRange.length > 0 {
                            let openLineStr = nsText.substring(with: openLineRange)
                            let langHint = CodeSyntaxHighlighter.extractedLanguage(from: openLineStr)
                            let language = CodeSyntaxLanguage(languageHint: langHint)
                            let palette = CodeSyntaxPalette.palette(for: typography)
                            CodeSyntaxHighlighter.highlightBody(
                                in: textStorage,
                                text: text,
                                bodyRange: bodyRange,
                                language: language,
                                palette: palette
                            )
                        }
                    }
                }

        // 2 bis. Tableaux Markdown (y compris imbriqués dans une citation `> | ... |`)
        var renderedTableRanges: [NSRange] = []

        for table in tables {
            renderedTableRanges.append(table.fullRange)
            let tableParagraphStyle = TableRenderer.makeParagraphStyle(
                lineSpacing: typography.lineSpacing,
                quoteDepth: table.quoteDepth
            )

            let fullIntersection = NSIntersectionRange(table.fullRange, targetRange)
            guard fullIntersection.length > 0 else { continue }

            var tableAttrs: [NSAttributedString.Key: Any] = [
                .valentineTable: table,
                .paragraphStyle: tableParagraphStyle,
                .font: baseFont,
                .foregroundColor: NSColor.clear
            ]
            if table.quoteDepth > 0 {
                tableAttrs[.valentineBlockquote] = table.quoteDepth
            }
            textStorage.addAttributes(tableAttrs, range: fullIntersection)

            let headerIntersection = NSIntersectionRange(table.headerRow.lineRange, targetRange)
            if headerIntersection.length > 0 {
                textStorage.addAttribute(.font, value: boldFont, range: headerIntersection)
            }

            let sepBodyLength = max(0, table.separatorLineRange.length - 1)
            if sepBodyLength > 0 {
                let sepBodyRange = NSRange(location: table.separatorLineRange.location, length: sepBodyLength)
                let collapsedStyle = NSMutableParagraphStyle()
                collapsedStyle.minimumLineHeight = 0.01
                collapsedStyle.maximumLineHeight = 0.01
                collapsedStyle.lineSpacing = 0
                collapsedStyle.paragraphSpacing = 0
                collapsedStyle.paragraphSpacingBefore = 0

                textStorage.addAttributes([
                    .font: hiddenMarkerFont,
                    .foregroundColor: NSColor.clear,
                    .paragraphStyle: collapsedStyle
                ], range: sepBodyRange)
            }

            TableRenderer.applyRowLayout(table.headerRow, table: table, to: textStorage)
            for bodyRow in table.bodyRows {
                TableRenderer.applyRowLayout(bodyRow, table: table, to: textStorage)
            }
        }

        // 2 ter. Images Markdown autonomes `![alt](img/...)`
        var renderedImageRanges: [NSRange] = []

        for renderedImage in images {
            renderedImageRanges.append(renderedImage.lineRange)
            let intersection = NSIntersectionRange(renderedImage.lineRange, targetRange)
            guard intersection.length > 0 else { continue }

            let imageParagraphStyle = ImageRenderer.makeParagraphStyle(
                for: renderedImage,
                lineSpacing: typography.lineSpacing,
                paragraphSpacing: typography.paragraphSpacing
            )

            textStorage.addAttributes([
                .valentineImage: renderedImage,
                .paragraphStyle: imageParagraphStyle
            ], range: intersection)

            hideRange(intersection, in: textStorage)
        }

        let structuralExcluded = codeBlockRanges + renderedTableRanges + renderedImageRanges

        // 3. Citations (> texte, >> imbriquée, >>> etc.)
        applyRegex(Self.blockquoteRegex, in: text, searchRange: targetRange, excluding: structuralExcluded) { match in
            let markerRange = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let markerString = nsText.substring(with: markerRange)
            let depth = max(1, min(markerString.reduce(0) { $0 + ($1 == ">" ? 1 : 0) }, 6))
            let quoteStyle = self.blockquoteParagraphStyle(forDepth: depth)

            textStorage.addAttributes([
                .valentineBlockquote: depth,
                .paragraphStyle: quoteStyle,
                .font: self.baseFont
            ], range: match.range)

            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: markerRange)
            if contentRange.length > 0 {
                textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: contentRange)
            }
        }

        // 3 bis. Blocs de code clôturés à l'intérieur d'une citation (> ```swift ... > ``` ou > ~~~)
        var quotedCodeRangesOnly: [NSRange] = []
        for item in quotedCodeBlockRanges {
            quotedCodeRangesOnly.append(item.range)
            let intersection = NSIntersectionRange(item.range, targetRange)
            guard intersection.length > 0 else { continue }

            let quoteBaseIndent = CGFloat(item.depth) * BlockquoteRenderer.indentPerLevel
            let quotedCodeStyle = Self.buildParagraphStyle(
                lineSpacing: typography.lineSpacing,
                headIndent: quoteBaseIndent + 12,
                tailIndent: -16
            )

            textStorage.addAttributes([
                .font: monoInlineFont,
                .foregroundColor: secondaryColor,
                .backgroundColor: codeFillColor,
                .paragraphStyle: quotedCodeStyle,
                .strikethroughStyle: 0,
                .underlineStyle: 0,
                .valentineBlockquote: item.depth
            ], range: intersection)

            let openLineRange = nsText.lineRange(for: NSRange(location: item.range.location, length: 0))
            let closeAnchor = max(item.range.location, NSMaxRange(item.range) - 1)
            let closeLineRange = nsText.lineRange(for: NSRange(location: closeAnchor, length: 0))

            let collapsedFenceStyle = NSMutableParagraphStyle()
            collapsedFenceStyle.minimumLineHeight = 0.01
            collapsedFenceStyle.maximumLineHeight = 0.01
            collapsedFenceStyle.lineSpacing = 0
            collapsedFenceStyle.paragraphSpacing = 0
            collapsedFenceStyle.paragraphSpacingBefore = 0

            let openHide = NSIntersectionRange(openLineRange, targetRange)
            if openHide.length > 0 {
                hideRange(openHide, in: textStorage)
                textStorage.addAttributes([
                    .backgroundColor: NSColor.clear,
                    .paragraphStyle: collapsedFenceStyle
                ], range: openHide)
            }

            let openVisible = NSIntersectionRange(openLineRange, targetRange)
                        if openVisible.length > 0 {
                            textStorage.addAttributes([
                                .font: monoInlineFont,
                                .foregroundColor: syntaxColor
                            ], range: openVisible)
                        }

            if closeLineRange.location > openLineRange.location {
                            let closeVisible = NSIntersectionRange(closeLineRange, targetRange)
                            if closeVisible.length > 0 {
                                textStorage.addAttributes([
                                    .font: monoInlineFont,
                                    .foregroundColor: syntaxColor
                                ], range: closeVisible)
                            }
                        }

            var scanPos = NSMaxRange(openLineRange)
            let scanEnd = closeLineRange.location
            while scanPos < scanEnd {
                let lineR = nsText.lineRange(for: NSRange(location: scanPos, length: 0))
                let lineStr = nsText.substring(with: lineR) as NSString
                if let qMatch = Self.blockquoteRegex.firstMatch(in: lineStr as String, range: NSRange(location: 0, length: lineStr.length)) {
                    let prefixRange = NSRange(location: lineR.location + qMatch.range(at: 1).location, length: qMatch.range(at: 1).length)
                    let isCaretOnLine = self.isSelectionOnLine(lineR, selectedRange: selectedRange, textLength: nsText.length)

                    textStorage.addAttribute(.backgroundColor, value: NSColor.clear, range: prefixRange)
                    if isCaretOnLine {
                        textStorage.addAttribute(.foregroundColor, value: syntaxColor, range: prefixRange)
                    } else {
                        hideRange(prefixRange, in: textStorage)
                    }
                }
                scanPos = NSMaxRange(lineR)
            }
        }

        let excludedRanges = structuralExcluded + quotedCodeRangesOnly

        // 4. Titres (# Titre et > ### Titre dans une citation)
        applyRegex(Self.headingRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let quotePrefixRange = match.range(at: 1)
            let hashesRange = match.range(at: 2)
            let spaceRange = match.range(at: 3)
            let titleContentRange = match.range(at: 4)
            let markerRange = NSRange(location: hashesRange.location, length: hashesRange.length + spaceRange.length)
            let styledRange = NSRange(location: hashesRange.location, length: NSMaxRange(titleContentRange) - hashesRange.location)
            
            let level = hashesRange.length
            let headingFont = self.headingFonts[level] ?? self.boldFont
            let lineRange = nsText.lineRange(for: match.range)
            _ = self.isSelectionOnLine(lineRange, selectedRange: selectedRange, textLength: nsText.length)
            
            let quotePrefixStr = quotePrefixRange.length > 0 ? nsText.substring(with: quotePrefixRange) : ""
            let quoteDepth = quotePrefixStr.reduce(0) { $0 + ($1 == ">" ? 1 : 0) }
            
            if quoteDepth == 0 {
                let isCollapsed = textView.map { HeadingRenderer.isHeadingCollapsed(at: match.range.location, in: $0) } ?? false
                let hasContent: Bool = {
                    guard let idx = headingIndexByLocation[match.range.location] else {
                        return false
                    }
                    return HeadingRenderer.foldableContentRange(forHeadingAt: idx, in: scannedHeadings, textLength: nsText.length).length > 0
                }()
                
                let headingStyle = (match.range.location == 0
                                    ? self.firstLineHeadingParagraphStyles[level]
                                    : self.headingParagraphStyles[level]) ?? self.flatParagraphStyle
                
                let renderedHeading = ValentineRenderedHeading(
                    level: level,
                    lineRange: match.range,
                    markerRange: markerRange,
                    isCollapsed: isCollapsed,
                    hasFoldableContent: hasContent
                )
                
                textStorage.addAttributes([
                    .font: headingFont,
                    .foregroundColor: self.textColor,
                    .paragraphStyle: headingStyle,
                    .valentineHeading: renderedHeading
                ], range: match.range)
            } else {
                let quotedHeadingStyle = NSMutableParagraphStyle()
                let indent = CGFloat(min(quoteDepth, 6)) * BlockquoteRenderer.indentPerLevel
                quotedHeadingStyle.lineSpacing = self.typography.lineSpacing
                quotedHeadingStyle.paragraphSpacing = self.typography.paragraphSpacing * 0.6
                quotedHeadingStyle.paragraphSpacingBefore = round(headingFont.pointSize * 0.25)
                quotedHeadingStyle.firstLineHeadIndent = indent
                quotedHeadingStyle.headIndent = indent
                quotedHeadingStyle.lineBreakMode = .byWordWrapping
                
                textStorage.addAttribute(.paragraphStyle, value: quotedHeadingStyle, range: match.range)
                textStorage.addAttributes([
                    .font: headingFont,
                    .foregroundColor: self.textColor
                ], range: styledRange)
            }
            
                self.hideRange(markerRange, in: textStorage)
            }
        

        // 5. Règles horizontales (---- , ***, ___, y compris dans une citation)
        applyRegex(Self.hrRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let lineRange = nsText.lineRange(for: match.range)
            let isCaretOnLine = self.isSelectionOnLine(lineRange, selectedRange: selectedRange, textLength: nsText.length)

            let existingQuoteDepth = (textStorage.attribute(.valentineBlockquote, at: match.range.location, effectiveRange: nil) as? Int) ?? 0
            let ruleParagraphStyle = existingQuoteDepth > 0
                ? self.blockquoteParagraphStyle(forDepth: existingQuoteDepth)
                : self.flatParagraphStyle

            if isCaretOnLine {
                textStorage.addAttributes([
                    .valentineHorizontalRule: false,
                    .paragraphStyle: ruleParagraphStyle,
                    .foregroundColor: self.syntaxColor
                ], range: match.range)
            } else {
                textStorage.addAttributes([
                    .valentineHorizontalRule: true,
                    .paragraphStyle: ruleParagraphStyle
                ], range: match.range)
                hideRange(match.range, in: textStorage)
            }
        }

        // 6. Listes à puces (- / * / +, y compris dans une citation et multi-niveaux)
        applyRegex(Self.bulletListRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let quotePrefixStr = nsText.substring(with: match.range(at: 1))
            let quoteDepth = quotePrefixStr.reduce(0) { $0 + ($1 == ">" ? 1 : 0) }
            let indentStr = nsText.substring(with: match.range(at: 2))
            let expandedIndentCount = indentStr.reduce(into: 0) { count, ch in
                count += (ch == "\t") ? 2 : 1
            }
            let listStyle = self.bulletListParagraphStyle(forIndentColumns: expandedIndentCount, quoteDepth: quoteDepth)

            textStorage.addAttribute(.paragraphStyle, value: listStyle, range: match.range)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: match.range(at: 3))
        }

        // 6 bis. Listes de tâches (- [ ] / - [x], y compris imbriquées et dans une citation)
        applyRegex(Self.taskListRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let quotePrefixStr = nsText.substring(with: match.range(at: 1))
            let quoteDepth = quotePrefixStr.reduce(0) { $0 + ($1 == ">" ? 1 : 0) }
            let indentStr = nsText.substring(with: match.range(at: 2))
            let expandedIndentCount = indentStr.reduce(into: 0) { count, ch in
                count += (ch == "\t") ? 2 : 1
            }
            let checkboxRange = match.range(at: 4)
            let stateChar = nsText.substring(with: match.range(at: 5))
            let contentRange = match.range(at: 7)
            let isChecked = (stateChar == "x" || stateChar == "X")

            let listStyle = self.bulletListParagraphStyle(forIndentColumns: expandedIndentCount, quoteDepth: quoteDepth)
            textStorage.addAttribute(.paragraphStyle, value: listStyle, range: match.range)
            textStorage.addAttribute(.foregroundColor, value: NSColor.clear, range: checkboxRange)

            if isChecked && contentRange.length > 0 {
                textStorage.addAttributes([
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    .foregroundColor: self.secondaryColor
                ], range: contentRange)
            }
        }

        // 7. Listes numérotées (1. , y compris imbriquées et dans une citation)
        applyRegex(Self.numberedListRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let quotePrefixStr = nsText.substring(with: match.range(at: 1))
            let quoteDepth = quotePrefixStr.reduce(0) { $0 + ($1 == ">" ? 1 : 0) }
            let indentStr = nsText.substring(with: match.range(at: 2))
            let expandedIndentCount = indentStr.reduce(into: 0) { count, ch in
                count += (ch == "\t") ? 2 : 1
            }
            let listStyle = self.bulletListParagraphStyle(forIndentColumns: expandedIndentCount + 1, quoteDepth: quoteDepth)

            textStorage.addAttribute(.paragraphStyle, value: listStyle, range: match.range)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: match.range(at: 3))
        }

        // 8. Définitions de notes de bas de page ([^1]: note) et lignes de continuation indentées
        applyRegex(Self.footnoteDefRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            textStorage.addAttribute(.paragraphStyle, value: self.definitionParagraphStyle, range: match.range)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: match.range(at: 1))
            textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: match.range(at: 2))

            var nextPos = NSMaxRange(nsText.lineRange(for: match.range))
            while nextPos < NSMaxRange(targetRange) {
                let contLineRange = nsText.lineRange(for: NSRange(location: nextPos, length: 0))
                let contLine = nsText.substring(with: contLineRange)
                let trimmedCont = contLine.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmedCont.isEmpty { break }

                let hasIndent = contLine.hasPrefix("  ") || contLine.hasPrefix("\t")
                guard hasIndent else { break }

                textStorage.addAttribute(.paragraphStyle, value: self.definitionParagraphStyle, range: contLineRange)
                textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: contLineRange)
                nextPos = NSMaxRange(contLineRange)
            }
        }

        // 8 bis. Listes de définitions (Terme suivi de `: Définition`)
        applyRegex(Self.definitionLineRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let colonRange = match.range(at: 1)
            let defRange = match.range(at: 2)

            textStorage.addAttribute(.paragraphStyle, value: self.definitionParagraphStyle, range: match.range)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: colonRange)
            textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: defRange)

            let defLineRange = nsText.lineRange(for: match.range)
            if defLineRange.location > 0 {
                let prevLineRange = nsText.lineRange(for: NSRange(location: defLineRange.location - 1, length: 0))
                let prevLine = nsText.substring(with: prevLineRange)
                let prevTrimmed = prevLine.trimmingCharacters(in: .whitespacesAndNewlines)
                let intersectsExcluded = excludedRanges.contains { NSIntersectionRange($0, prevLineRange).length > 0 }
                if !intersectsExcluded &&
                   !prevTrimmed.isEmpty &&
                   !prevTrimmed.hasPrefix(":") &&
                   !prevTrimmed.hasPrefix("#") &&
                   !prevTrimmed.hasPrefix(">") &&
                   !prevTrimmed.hasPrefix("-") &&
                   !prevTrimmed.hasPrefix("*") {
                    var trimmedLen = prevLineRange.length
                    while trimmedLen > 0 {
                        let ch = nsText.character(at: prevLineRange.location + trimmedLen - 1)
                        if ch == 10 || ch == 13 { trimmedLen -= 1 } else { break }
                    }
                    if trimmedLen > 0 {
                        let termRange = NSRange(location: prevLineRange.location, length: trimmedLen)
                        textStorage.addAttributes([
                            .font: self.boldFont,
                            .foregroundColor: self.textColor,
                            .paragraphStyle: self.flatParagraphStyle
                        ], range: termRange)
                    }
                }
            }
        }

        // 9. Références inline de notes de bas de page ([^1])
        applyRegex(Self.footnoteRefRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            textStorage.addAttributes([
                .foregroundColor: self.accentColor,
                .font: self.footnoteRefFont,
                .baselineOffset: 4
            ], range: match.range(at: 1))
        }

        // 10. Liens ([texte](url))
        let linkColor = self.typography.usesThemedAccents ? self.accentColor : self.syntaxColor
        applyRegex(Self.linkRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let fullLinkRange = match.range(at: 0)
            let openBracket = match.range(at: 1)
            let labelRange = match.range(at: 2)
            let urlString = nsText.substring(with: match.range(at: 4))

            textStorage.addAttribute(.foregroundColor, value: linkColor, range: labelRange)
            textStorage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: labelRange)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openBracket)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: match.range(at: 3))
            textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: match.range(at: 4))
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: match.range(at: 5))

            if let url = URL(string: urlString) {
                textStorage.addAttribute(.link, value: url, range: fullLinkRange)
            }
        }

        // 11. Surlignage (==texte==)
        applyRegex(Self.highlightRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)

            textStorage.addAttribute(.backgroundColor, value: self.highlightFillColor, range: contentRange)
            textStorage.addAttribute(.foregroundColor, value: self.highlightTextColor, range: contentRange)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
        }

        // 12. Biffé (~~texte~~)
        applyRegex(Self.strikethroughRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)

            textStorage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: contentRange)
            textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: contentRange)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
        }

        // 12 bis. Souligné (~texte~)
        applyRegex(Self.underlineRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)

            textStorage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: contentRange)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
        }

        // 12 ter. Gras italique (***texte*** ou ___texte___)
        applyRegex(Self.boldItalicRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)

            if let heading = textStorage.attribute(.valentineHeading, at: contentRange.location, effectiveRange: nil) as? ValentineRenderedHeading {
                let hSize = self.headingFonts[heading.level]?.pointSize ?? self.typography.fontSize
                let hFont = self.typography.headingFont(size: hSize, weight: .bold, italic: true)
                textStorage.addAttribute(.font, value: hFont, range: contentRange)
            } else {
                textStorage.addAttribute(.font, value: self.boldItalicFont, range: contentRange)
            }
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
        }

        // 13. Gras (**texte**)
        applyRegex(Self.boldRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)

            let hasLeadingStar = openMarker.location > 0 && nsText.character(at: openMarker.location - 1) == 42
            let hasTrailingStar = NSMaxRange(closeMarker) < nsText.length && nsText.character(at: NSMaxRange(closeMarker)) == 42
            guard !(hasLeadingStar && hasTrailingStar) else { return }

            let existingFont = textStorage.attribute(.font, at: contentRange.location, effectiveRange: nil) as? NSFont
            let isAlreadyItalic = existingFont?.fontDescriptor.symbolicTraits.contains(.italic) ?? false
            if let heading = textStorage.attribute(.valentineHeading, at: contentRange.location, effectiveRange: nil) as? ValentineRenderedHeading {
                let hSize = self.headingFonts[heading.level]?.pointSize ?? self.typography.fontSize
                let hFont = self.typography.headingFont(size: hSize, weight: .bold, italic: isAlreadyItalic)
                textStorage.addAttribute(.font, value: hFont, range: contentRange)
            } else {
                textStorage.addAttribute(.font, value: isAlreadyItalic ? self.boldItalicFont : self.boldFont, range: contentRange)
            }
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
        }

        // 14. Italique (*texte* ou _texte_)
        applyRegex(Self.italicRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)

            let existingFont = textStorage.attribute(.font, at: contentRange.location, effectiveRange: nil) as? NSFont
            let isAlreadyBold = existingFont?.fontDescriptor.symbolicTraits.contains(.bold) ?? false
            if let heading = textStorage.attribute(.valentineHeading, at: contentRange.location, effectiveRange: nil) as? ValentineRenderedHeading {
                let hSize = self.headingFonts[heading.level]?.pointSize ?? self.typography.fontSize
                let baseWeight: NSFont.Weight = (heading.level < 5 || isAlreadyBold) ? .bold : .regular
                let hFont = self.typography.headingFont(size: hSize, weight: baseWeight, italic: true)
                textStorage.addAttribute(.font, value: hFont, range: contentRange)
            } else {
                textStorage.addAttribute(.font, value: isAlreadyBold ? self.boldItalicFont : self.italicFont, range: contentRange)
            }
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
            textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
        }

        // 14 bis. Balises HTML brutes (blocs conteneurs + balises inline)
        if text.contains("<") {
            applyRegex(Self.htmlBlockContainerLineRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
                textStorage.addAttribute(.paragraphStyle, value: self.flatParagraphStyle, range: match.range)
            }

            applyRegex(Self.htmlSummaryRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
                let contentRange = match.range(at: 2)
                textStorage.addAttribute(.paragraphStyle, value: self.flatParagraphStyle, range: match.range)
                textStorage.addAttributes([
                    .font: self.boldFont,
                    .foregroundColor: self.textColor
                ], range: contentRange)
            }

            applyRegex(Self.htmlTagRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: match.range)
            }

            applyRegex(Self.htmlKbdRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
                let contentRange = match.range(at: 2)
                textStorage.addAttributes([
                    .font: self.monoInlineFont,
                    .foregroundColor: self.textColor,
                    .backgroundColor: self.codeFillColor
                ], range: contentRange)
            }

            applyRegex(Self.htmlMarkRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
                let contentRange = match.range(at: 2)
                textStorage.addAttributes([
                    .backgroundColor: self.highlightFillColor,
                    .foregroundColor: self.highlightTextColor
                ], range: contentRange)
            }

            applyRegex(Self.htmlSubRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
                let contentRange = match.range(at: 2)
                textStorage.addAttributes([
                    .font: self.subSupFont,
                    .baselineOffset: -3
                ], range: contentRange)
            }

            applyRegex(Self.htmlSupRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
                let contentRange = match.range(at: 2)
                textStorage.addAttributes([
                    .font: self.subSupFont,
                    .baselineOffset: 4
                ], range: contentRange)
            }

            applyRegex(Self.htmlDelRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
                let contentRange = match.range(at: 2)
                textStorage.addAttributes([
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                    .foregroundColor: self.secondaryColor
                ], range: contentRange)
            }

            applyRegex(Self.htmlUnderlineRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
                let contentRange = match.range(at: 2)
                textStorage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: contentRange)
            }

            applyRegex(Self.htmlCommentRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
                textStorage.addAttributes([
                    .font: self.italicFont,
                    .foregroundColor: self.syntaxColor
                ], range: match.range)
            }
        }

        // 15. Code inline (`code`)
                var inlineCodeRanges: [NSRange] = []
                let inlineCodeTextColor = self.typography.usesThemedAccents ? self.accentColor : self.syntaxColor
                applyRegex(Self.inlineCodeRegex, in: text, searchRange: targetRange, excluding: excludedRanges) { match in
                    let fullCodeRange = match.range(at: 0)
                    inlineCodeRanges.append(fullCodeRange)
                    textStorage.addAttribute(.foregroundColor, value: inlineCodeTextColor, range: fullCodeRange)
                    textStorage.addAttribute(.backgroundColor, value: self.codeFillColor, range: fullCodeRange)
                }

                // 15 bis. Étiquettes inline (#tag, #projet/v1.4)
                let tagAccent = self.typography.usesThemedAccents ? self.accentColor : self.syntaxColor
                let tagFont = self.typography.fontFamily.makeFont(size: self.typography.fontSize, weight: .medium)

                applyRegex(Self.inlineTagRegex, in: text, searchRange: targetRange, excluding: excludedRanges + inlineCodeRanges) { match in
                    let tagRange = match.range
                    let loc = tagRange.location

                    let isLink = textStorage.attribute(.link, at: loc, effectiveRange: nil) != nil
                    let isHeading = textStorage.attribute(.valentineHeading, at: loc, effectiveRange: nil) != nil
                    guard !isLink, !isHeading else { return }

                    textStorage.addAttributes([
                        .foregroundColor: tagAccent,
                        .font: tagFont,
                        .valentineTag: true
                    ], range: tagRange)
                }

        // 16. Commentaires (%%texte%%)
        if let commentMatches = allCommentMatches {
            for match in commentMatches {
                let intersection = NSIntersectionRange(match.range, targetRange)
                guard intersection.length > 0 else { continue }
                let intersectsExcluded = excludedRanges.contains { NSIntersectionRange($0, match.range).length > 0 }
                guard !intersectsExcluded else { continue }

                let openMarker = match.range(at: 1)
                let commentBodyRange = match.range(at: 2)
                let closeMarker = match.range(at: 3)

                textStorage.addAttributes([
                    .font: self.italicFont,
                    .foregroundColor: self.secondaryColor
                ], range: commentBodyRange)
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
            }
        }

        // 16 bis. Esprit machine à écrire : alinéa en début de paragraphe (après ligne vide ou juste sous un titre)
                if typography.firstLineIndentPoints > 0 {
                    var pos = targetRange.location
                    let endPos = NSMaxRange(targetRange)
                    while pos < endPos {
                        let lineRange = nsText.lineRange(for: NSRange(location: pos, length: 0))
                        pos = NSMaxRange(lineRange)

                        guard lineRange.location > 0 else { continue }
                        let currentStyle = textStorage.attribute(.paragraphStyle, at: lineRange.location, effectiveRange: nil) as? NSParagraphStyle
                        guard currentStyle === defaultParagraphStyle else { continue }

                        let prevLineRange = nsText.lineRange(for: NSRange(location: lineRange.location - 1, length: 0))
                        let prevLineIsHeading = textStorage.attribute(.valentineHeading, at: prevLineRange.location, effectiveRange: nil) != nil
                        guard !prevLineIsHeading else { continue }

                        let prevLineTrimmed = nsText.substring(with: prevLineRange).trimmingCharacters(in: .whitespacesAndNewlines)
                        let currentLineTrimmed = nsText.substring(with: lineRange).trimmingCharacters(in: .whitespacesAndNewlines)

                        if !prevLineTrimmed.isEmpty && !currentLineTrimmed.isEmpty {
                            textStorage.addAttribute(.paragraphStyle, value: flatParagraphStyle, range: lineRange)
                        }
                    }
                }

        // 17. Masquage visuel des sections de titres repliées
        if let textView, !scannedHeadings.isEmpty {
            let hasAnyCollapsed = scannedHeadings.contains {
                HeadingRenderer.isHeadingCollapsed(at: $0.lineRange.location, in: textView)
            }
            if hasAnyCollapsed {
                let collapsedParagraphStyle = NSMutableParagraphStyle()
                collapsedParagraphStyle.minimumLineHeight = 0.01
                collapsedParagraphStyle.maximumLineHeight = 0.01
                collapsedParagraphStyle.lineSpacing = 0
                collapsedParagraphStyle.paragraphSpacing = 0
                collapsedParagraphStyle.paragraphSpacingBefore = 0

                for (idx, item) in scannedHeadings.enumerated() where HeadingRenderer.isHeadingCollapsed(at: item.lineRange.location, in: textView) {
                    let foldRange = HeadingRenderer.foldableContentRange(forHeadingAt: idx, in: scannedHeadings, textLength: nsText.length)
                    let clipped = NSIntersectionRange(foldRange, targetRange)
                    guard clipped.length > 0 else { continue }

                    textStorage.removeAttribute(.valentineHeading, range: clipped)
                                        textStorage.removeAttribute(.valentineBlockquote, range: clipped)
                                        textStorage.removeAttribute(.valentineHorizontalRule, range: clipped)
                                        textStorage.removeAttribute(.valentineCodeBlock, range: clipped)
                                        textStorage.removeAttribute(.valentineTable, range: clipped)
                                        textStorage.removeAttribute(.valentineImage, range: clipped)
                                        textStorage.removeAttribute(.valentineTag, range: clipped)
                    textStorage.addAttributes([
                        .valentineFolded: true,
                        .font: hiddenMarkerFont,
                        .foregroundColor: NSColor.clear,
                        .backgroundColor: NSColor.clear,
                        .paragraphStyle: collapsedParagraphStyle,
                        .strikethroughStyle: 0,
                        .underlineStyle: 0
                    ], range: clipped)
                }
            }
        }

        textStorage.endEditing()
    }

    // MARK: - Cache structurel & pré-filtrage

    private func resolveStructuralScan(
        for text: String,
        nsText: NSString,
        effectiveColumnWidth: CGFloat,
        documentURL: URL?,
        onAsyncImageReady: (() -> Void)?
    ) -> StructuralScanCache {
        if let cached = structuralCache,
           cached.text == text,
           abs(cached.columnWidth - effectiveColumnWidth) < 0.5,
           cached.documentURL == documentURL {
            return cached
        }

        var codeBlockRanges = text.contains("```")
            ? CodeBlockRenderer.findCodeBlockRanges(in: text)
            : []

        if text.contains("~~~") {
            let tildeRanges = findTildeCodeBlockRanges(in: nsText, excluding: codeBlockRanges)
            codeBlockRanges.append(contentsOf: tildeRanges)
        }

        let quotedCodeBlockRanges = ((text.contains("```") || text.contains("~~~")) && text.contains(">"))
            ? findQuotedCodeBlockRanges(in: nsText, excluding: codeBlockRanges)
            : []

        let allCodeExcluded = codeBlockRanges + quotedCodeBlockRanges.map(\.range)

        let tables = text.contains("|")
            ? TableRenderer.findTables(
                in: text,
                excluding: allCodeExcluded,
                regularFont: baseFont,
                headerFont: boldFont,
                editorColumnWidth: effectiveColumnWidth
            )
            : []

        let images = text.contains("![")
            ? ImageRenderer.findImages(
                in: text,
                excluding: allCodeExcluded + tables.map(\.fullRange),
                documentURL: documentURL,
                editorColumnWidth: effectiveColumnWidth,
                onAsyncImageReady: onAsyncImageReady
            )
            : []

        let scannedHeadings = text.contains("#")
            ? HeadingRenderer.scanHeadings(in: nsText)
            : []

        var headingIndexByLocation: [Int: Int] = [:]
        headingIndexByLocation.reserveCapacity(scannedHeadings.count)
        for (idx, item) in scannedHeadings.enumerated() {
            headingIndexByLocation[item.lineRange.location] = idx
        }

        let fresh = StructuralScanCache(
            text: text,
            columnWidth: effectiveColumnWidth,
            documentURL: documentURL,
            codeBlockRanges: codeBlockRanges,
            quotedCodeBlockRanges: quotedCodeBlockRanges,
            tables: tables,
            images: images,
            scannedHeadings: scannedHeadings,
            headingIndexByLocation: headingIndexByLocation
        )
        structuralCache = fresh
        return fresh
    }

    private func findTildeCodeBlockRanges(
        in nsText: NSString,
        excluding excludedRanges: [NSRange]
    ) -> [NSRange] {
        let totalLength = nsText.length
        var results: [NSRange] = []
        var location = 0
        var openStart: Int?
        var openTildeCount = 3

        while location < totalLength {
            let lineRange = nsText.lineRange(for: NSRange(location: location, length: 0))
            location = NSMaxRange(lineRange)

            if excludedRanges.contains(where: { NSIntersectionRange($0, lineRange).length > 0 }) {
                continue
            }

            let lineStr = nsText.substring(with: lineRange) as NSString
            if let match = Self.tildeFenceRegex.firstMatch(in: lineStr as String, range: NSRange(location: 0, length: lineStr.length)) {
                let tildesLen = match.range(at: 1).length
                let trailing = lineStr.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)

                if let start = openStart {
                    if tildesLen >= openTildeCount && trailing.isEmpty {
                        results.append(NSRange(location: start, length: NSMaxRange(lineRange) - start))
                        openStart = nil
                    }
                } else {
                    openStart = lineRange.location
                    openTildeCount = tildesLen
                }
            }
        }

        if let start = openStart {
            results.append(NSRange(location: start, length: totalLength - start))
        }
        return results
    }

    private func findQuotedCodeBlockRanges(
        in nsText: NSString,
        excluding excludedRanges: [NSRange]
    ) -> [(range: NSRange, depth: Int)] {
        let totalLength = nsText.length
        var results: [(range: NSRange, depth: Int)] = []
        var location = 0
        var openStart: Int?
        var openDepth = 1
        var openFenceChar: unichar = 96
        var openFenceLen = 3

        while location < totalLength {
            let lineRange = nsText.lineRange(for: NSRange(location: location, length: 0))
            location = NSMaxRange(lineRange)

            if excludedRanges.contains(where: { NSIntersectionRange($0, lineRange).length > 0 }) {
                continue
            }

            let lineStr = nsText.substring(with: lineRange) as NSString
            if let match = Self.quotedFenceRegex.firstMatch(in: lineStr as String, range: NSRange(location: 0, length: lineStr.length)) {
                let prefix = lineStr.substring(with: match.range(at: 1))
                let fenceRange = match.range(at: 2)
                let fenceChar = lineStr.character(at: fenceRange.location)
                let depth = max(1, min(prefix.reduce(0) { $0 + ($1 == ">" ? 1 : 0) }, 6))

                if let start = openStart {
                    if fenceChar == openFenceChar && fenceRange.length >= openFenceLen {
                        results.append((range: NSRange(location: start, length: NSMaxRange(lineRange) - start), depth: openDepth))
                        openStart = nil
                    }
                } else {
                    openStart = lineRange.location
                    openDepth = depth
                    openFenceChar = fenceChar
                    openFenceLen = fenceRange.length
                }
            } else if openStart != nil {
                let trimmed = (lineStr as String).trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.hasPrefix(">") {
                    openStart = nil
                }
            }
        }

        return results
    }

    private func isSelectionOnLine(_ lineRange: NSRange, selectedRange: NSRange?, textLength: Int) -> Bool {
        guard let selectedRange else { return false }
        if selectedRange.length == 0 {
            return selectedRange.location >= lineRange.location
                && selectedRange.location <= NSMaxRange(lineRange)
                && (selectedRange.location < NSMaxRange(lineRange) || NSMaxRange(lineRange) == textLength)
        }
        return NSIntersectionRange(selectedRange, lineRange).length > 0
    }

    private func bulletListParagraphStyle(forIndentColumns indentColumns: Int, quoteDepth: Int = 0) -> NSParagraphStyle {
        let cacheKey = "\(quoteDepth):\(indentColumns)"
        if let cached = bulletListStyleCache[cacheKey] {
            return cached
        }
        let quoteBaseIndent = CGFloat(min(quoteDepth, 6)) * BlockquoteRenderer.indentPerLevel
        let prefixChars = CGFloat(indentColumns + 2)
        let hangIndent = quoteBaseIndent + round(baseCharWidth * prefixChars)

        let listStyle = NSMutableParagraphStyle()
        listStyle.lineSpacing = typography.lineSpacing
        listStyle.lineBreakMode = .byWordWrapping
        listStyle.firstLineHeadIndent = quoteBaseIndent
        listStyle.headIndent = hangIndent
        bulletListStyleCache[cacheKey] = listStyle
        return listStyle
    }

    private func blockquoteParagraphStyle(forDepth depth: Int) -> NSParagraphStyle {
        if let cached = blockquoteStyleCache[depth] {
            return cached
        }
        let indent = CGFloat(depth) * BlockquoteRenderer.indentPerLevel
        let style = Self.buildParagraphStyle(
            lineSpacing: typography.lineSpacing,
            paragraphSpacing: typography.paragraphSpacing,
            headIndent: indent
        )
        blockquoteStyleCache[depth] = style
        return style
    }

    private func rangesOverlapOrTouch(_ lhs: NSRange, _ rhs: NSRange) -> Bool {
        if NSIntersectionRange(lhs, rhs).length > 0 {
            return true
        }
        return NSMaxRange(lhs) == rhs.location || NSMaxRange(rhs) == lhs.location
    }

    private static func buildHeadingFonts(for typography: ValentineTypographySnapshot) -> [Int: NSFont] {
        let sizes: [Int: CGFloat] = [
            1: 40,
            2: 32,
            3: 28,
            4: 24,
            5: 20,
            6: 18
        ]

        var result: [Int: NSFont] = [:]
        for level in 1...6 {
            let size = sizes[level] ?? typography.fontSize
            let weight: NSFont.Weight = level >= 5 ? .regular : .bold
            result[level] = typography.headingFont(size: size, weight: weight)
        }
        return result
    }

    private static func buildHeadingParagraphStyles(
        for typography: ValentineTypographySnapshot,
        headingFonts: [Int: NSFont]
    ) -> (regular: [Int: NSParagraphStyle], firstLine: [Int: NSParagraphStyle]) {
        var regular: [Int: NSParagraphStyle] = [:]
        var firstLine: [Int: NSParagraphStyle] = [:]

        for level in 1...6 {
            let fontSize = headingFonts[level]?.pointSize ?? typography.fontSize

            let regStyle = NSMutableParagraphStyle()
            regStyle.lineSpacing = typography.lineSpacing
            regStyle.paragraphSpacing = typography.paragraphSpacing
            regStyle.paragraphSpacingBefore = round(fontSize * 0.45)
            regStyle.lineBreakMode = .byWordWrapping
            regular[level] = regStyle

            let firstStyle = NSMutableParagraphStyle()
            firstStyle.lineSpacing = typography.lineSpacing
            firstStyle.paragraphSpacing = typography.paragraphSpacing
            firstStyle.paragraphSpacingBefore = 0
            firstStyle.lineBreakMode = .byWordWrapping
            firstLine[level] = firstStyle
        }

        return (regular: regular, firstLine: firstLine)
    }

    private static func buildParagraphStyle(
        lineSpacing: CGFloat,
        paragraphSpacing: CGFloat = 0,
        firstLineIndent: CGFloat = 0,
        headIndent: CGFloat = 0,
        tailIndent: CGFloat = 0
    ) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        style.paragraphSpacing = paragraphSpacing
        style.lineBreakMode = .byWordWrapping
        if headIndent != 0 {
            style.firstLineHeadIndent = headIndent
            style.headIndent = headIndent
        } else if firstLineIndent != 0 {
            style.firstLineHeadIndent = firstLineIndent
        }
        if tailIndent != 0 {
            style.tailIndent = tailIndent
        }
        return style
    }

    private func hideRange(_ range: NSRange, in textStorage: NSTextStorage) {
        guard range.length > 0, NSMaxRange(range) <= textStorage.length else { return }
        textStorage.addAttributes([
            .font: hiddenMarkerFont,
            .foregroundColor: NSColor.clear
        ], range: range)
    }

    private func applyRegex(
        _ regex: NSRegularExpression,
        in text: String,
        searchRange: NSRange,
        excluding excludedRanges: [NSRange],
        handler: (NSTextCheckingResult) -> Void
    ) {
        regex.enumerateMatches(in: text, options: [], range: searchRange) { match, _, _ in
            guard let match = match else { return }
            let intersectsExcluded = excludedRanges.contains { NSIntersectionRange($0, match.range).length > 0 }
            if !intersectsExcluded {
                handler(match)
            }
        }
    }
}
