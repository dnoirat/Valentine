import AppKit

extension NSAttributedString.Key {
    static let valentineTable = NSAttributedString.Key("ValentineTable")
}

enum TableNavigationAction {
    case nextCell
    case previousCell
    case newRowOrExit
}

enum TableStructureMutation {
    case insertRowAbove
    case insertRowBelow
    case deleteRow
    case insertColumnLeft
    case insertColumnRight
    case deleteColumn
    case setColumnAlignment(MarkdownTableBlock.ColumnAlignment)
    case deleteTable
}

struct ActiveTableCellContext: Equatable {
    let tableFullRange: NSRange
    let isHeader: Bool
    let bodyRowIndex: Int?
    let columnIndex: Int
    let columnCount: Int
    let alignment: MarkdownTableBlock.ColumnAlignment
    let cellRect: NSRect
    let insertionLocation: Int
}

struct MarkdownTableBlock: Hashable {
    enum ColumnAlignment: Sendable, Hashable {
        case left
        case center
        case right
    }

    struct CellSpan: Hashable {
        let columnIndex: Int
        let text: String
        let renderedAttributedText: NSAttributedString
        let rawToRenderedOffsets: [Int]
        let leadingPipeRange: NSRange?
        let leadingSpacesRange: NSRange?
        let contentRange: NSRange
        let trailingSpacesRange: NSRange?
        let trailingPipeRange: NSRange?
        let renderedWidth: CGFloat
        let wrappedHeight: CGFloat
    }

    struct RowLayout: Hashable {
        let lineRange: NSRange
        let cells: [CellSpan]
    }

    let fullRange: NSRange
    let headerRow: RowLayout
    let separatorLineRange: NSRange
    let bodyRows: [RowLayout]
    let alignments: [ColumnAlignment]
    let columnCount: Int
    let regularFont: NSFont
    let headerFont: NSFont
    var editorColumnWidth: CGFloat
    let quoteDepth: Int

    nonisolated var effectiveTableWidth: CGFloat {
        let quoteInset = CGFloat(min(max(0, quoteDepth), 6)) * BlockquoteRenderer.indentPerLevel
        return max(40, editorColumnWidth - quoteInset)
    }

    nonisolated var columnWidth: CGFloat {
        guard columnCount > 0 else { return 0 }
        return effectiveTableWidth / CGFloat(columnCount)
    }

    nonisolated func columnOffsetX(at index: Int) -> CGFloat {
        guard index > 0 else { return 0 }
        return CGFloat(min(index, columnCount)) * columnWidth
    }
}

enum TableRenderer {
    static let cornerRadius: CGFloat = 6
    static let borderWidth: CGFloat = 0.5
    static let verticalPadding: CGFloat = 4
    nonisolated static let cellHorizontalPadding: CGFloat = 14
    nonisolated static let activeCellTrailingReserve: CGFloat = 24
    nonisolated static let defaultEditorColumnWidth: CGFloat = 680

    /// Mémorise l'extrémité mobile active lors d'une sélection à la souris dans une cellule longue.
    static var activeDragFocusLocation: Int?

    private nonisolated static let separatorCellRegex = try! NSRegularExpression(pattern: #"^:?-{3,}:?$"#)
    private nonisolated static let quotePrefixRegex = try! NSRegularExpression(pattern: #"^[ \t]*((?:>[ \t]*)+)"#)
    private nonisolated static let linkRegex = try! NSRegularExpression(pattern: #"\[([^\[\]]+)\]\(([^()\s]+)\)"#)

    private nonisolated static let boldItalicStarRegex = try! NSRegularExpression(pattern: #"\*\*\*(.+?)\*\*\*"#)
    private nonisolated static let boldItalicUnderRegex = try! NSRegularExpression(pattern: #"___(.+?)___"#)
    private nonisolated static let boldStarRegex = try! NSRegularExpression(pattern: #"\*\*(.+?)\*\*"#)
    private nonisolated static let boldUnderRegex = try! NSRegularExpression(pattern: #"__(.+?)__"#)
    private nonisolated static let italicStarRegex = try! NSRegularExpression(pattern: #"(?<!\*)\*(?!\*)(.+?)(?<!\*)\*(?!\*)"#)
    private nonisolated static let italicUnderRegex = try! NSRegularExpression(pattern: #"(?<!_)_(?!_)(.+?)(?<!_)_(?!_)"#)
    private nonisolated static let strikethroughRegex = try! NSRegularExpression(pattern: #"~~(.+?)~~"#)

    nonisolated static func findTables(
        in text: String,
        excluding excludedRanges: [NSRange],
        regularFont: NSFont,
        headerFont: NSFont,
        editorColumnWidth: CGFloat = defaultEditorColumnWidth
    ) -> [MarkdownTableBlock] {
        let nsText = text as NSString
        let totalLength = nsText.length
        guard totalLength > 0 else { return [] }

        var lineRanges: [NSRange] = []
        var lineHasPipe: [Bool] = []
        var location = 0
        while location < totalLength {
            let lineRange = nsText.lineRange(for: NSRange(location: location, length: 0))
            lineRanges.append(lineRange)
            lineHasPipe.append(rangeContainsPipe(lineRange, in: nsText))
            location = NSMaxRange(lineRange)
        }

        var tables: [MarkdownTableBlock] = []
        var index = 0

        while index + 1 < lineRanges.count {
            guard lineHasPipe[index] && lineHasPipe[index + 1] else {
                index += 1
                continue
            }

            let headerRange = lineRanges[index]
            let sepRange = lineRanges[index + 1]

            let intersectsExcluded = excludedRanges.contains {
                NSIntersectionRange($0, headerRange).length > 0 || NSIntersectionRange($0, sepRange).length > 0
            }
            if intersectsExcluded {
                index += 1
                continue
            }

            let headerQuote = parseQuotePrefix(in: nsText, lineRange: headerRange)
            let sepQuote = parseQuotePrefix(in: nsText, lineRange: sepRange)
            guard headerQuote.depth == sepQuote.depth else {
                index += 1
                continue
            }

            let sepContentRange = NSRange(
                location: sepRange.location + sepQuote.prefixLength,
                length: max(0, sepRange.length - sepQuote.prefixLength)
            )
            let sepCells = parseRawCells(from: nsText.substring(with: sepContentRange))
            guard sepCells.count >= 2, isValidSeparatorRow(sepCells) else {
                index += 1
                continue
            }

            let columnCount = sepCells.count
            guard let headerRow = buildRowLayout(
                lineRange: headerRange,
                quotePrefixLength: headerQuote.prefixLength,
                nsText: nsText,
                expectedColumns: columnCount,
                font: headerFont,
                editorColumnWidth: editorColumnWidth,
                quoteDepth: headerQuote.depth
            ) else {
                index += 1
                continue
            }

            let alignments = sepCells.map(parseAlignment)
            var bodyRows: [MarkdownTableBlock.RowLayout] = []
            var nextIndex = index + 2

            while nextIndex < lineRanges.count {
                guard lineHasPipe[nextIndex] else { break }

                let candidateRange = lineRanges[nextIndex]
                if excludedRanges.contains(where: { NSIntersectionRange($0, candidateRange).length > 0 }) {
                    break
                }
                let candQuote = parseQuotePrefix(in: nsText, lineRange: candidateRange)
                guard candQuote.depth == headerQuote.depth else { break }

                guard let bodyRow = buildRowLayout(
                    lineRange: candidateRange,
                    quotePrefixLength: candQuote.prefixLength,
                    nsText: nsText,
                    expectedColumns: columnCount,
                    font: regularFont,
                    editorColumnWidth: editorColumnWidth,
                    quoteDepth: headerQuote.depth
                ) else {
                    break
                }
                bodyRows.append(bodyRow)
                nextIndex += 1
            }

            let endLocation = bodyRows.last.map { NSMaxRange($0.lineRange) } ?? NSMaxRange(sepRange)
            let fullRange = NSRange(location: headerRange.location, length: endLocation - headerRange.location)

            tables.append(
                MarkdownTableBlock(
                    fullRange: fullRange,
                    headerRow: headerRow,
                    separatorLineRange: sepRange,
                    bodyRows: bodyRows,
                    alignments: alignments,
                    columnCount: columnCount,
                    regularFont: regularFont,
                    headerFont: headerFont,
                    editorColumnWidth: editorColumnWidth,
                    quoteDepth: headerQuote.depth
                )
            )

            index = nextIndex
        }

        return tables
    }

    private nonisolated static func parseQuotePrefix(in nsText: NSString, lineRange: NSRange) -> (depth: Int, prefixLength: Int) {
        guard lineRange.length > 0 else { return (0, 0) }
        let lineStr = nsText.substring(with: lineRange) as NSString
        guard let match = quotePrefixRegex.firstMatch(in: lineStr as String, range: NSRange(location: 0, length: lineStr.length)) else {
            return (0, 0)
        }
        let prefix = lineStr.substring(with: match.range(at: 1))
        let depth = max(1, min(prefix.reduce(0) { $0 + ($1 == ">" ? 1 : 0) }, 6))
        return (depth, match.range.length)
    }

    private nonisolated static func rangeContainsPipe(_ range: NSRange, in nsText: NSString) -> Bool {
        let end = NSMaxRange(range)
        for idx in range.location..<end where nsText.character(at: idx) == 124 {
            return true
        }
        return false
    }

    nonisolated static func headerBandHeight(for table: MarkdownTableBlock) -> CGFloat {
        let maxTextHeight = table.headerRow.cells
            .filter { $0.columnIndex < table.columnCount }
            .map(\.wrappedHeight)
            .max() ?? 24
        return maxTextHeight + 10
    }

    nonisolated static func makeParagraphStyle(
        lineSpacing: CGFloat,
        quoteDepth: Int = 0,
        fixedRowHeight: CGFloat? = nil
    ) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing + 4
        style.lineBreakMode = .byClipping
        if let fixedRowHeight, fixedRowHeight > 0 {
            style.minimumLineHeight = fixedRowHeight
            style.maximumLineHeight = fixedRowHeight
        }
        if quoteDepth > 0 {
            let indent = CGFloat(min(quoteDepth, 6)) * BlockquoteRenderer.indentPerLevel
            style.firstLineHeadIndent = indent
            style.headIndent = indent
        }
        return style
    }

    nonisolated static func applyRowLayout(
        _ row: MarkdownTableBlock.RowLayout,
        table: MarkdownTableBlock,
        to textStorage: NSTextStorage
    ) {
        let clampedRange = NSIntersectionRange(row.lineRange, NSRange(location: 0, length: textStorage.length))
        guard clampedRange.length > 0 else { return }
        textStorage.addAttribute(.foregroundColor, value: NSColor.clear, range: clampedRange)

        if row.lineRange == table.headerRow.lineRange {
            let existingLineSpacing = (textStorage.attribute(.paragraphStyle, at: clampedRange.location, effectiveRange: nil) as? NSParagraphStyle)?.lineSpacing ?? 4
            let headerHeight = headerBandHeight(for: table)
            let headerStyle = makeParagraphStyle(
                lineSpacing: max(0, existingLineSpacing - 4),
                quoteDepth: table.quoteDepth,
                fixedRowHeight: headerHeight
            )
            textStorage.addAttribute(.paragraphStyle, value: headerStyle, range: clampedRange)
        }
    }

    nonisolated static func pipeCharacterRanges(in lineRange: NSRange, nsText: NSString) -> [NSRange] {
        let lineString = nsText.substring(with: lineRange) as NSString
        let positions = unescapedPipePositions(in: lineString, upTo: lineString.length)
        return positions.map { NSRange(location: lineRange.location + $0, length: 1) }
    }

    static func lineEndsWithNewline(_ lineRange: NSRange, in nsString: NSString) -> Bool {
        guard lineRange.length > 0, NSMaxRange(lineRange) <= nsString.length else { return false }
        let lastChar = nsString.character(at: NSMaxRange(lineRange) - 1)
        return lastChar == 10 || lastChar == 13
    }

    /// Calcule le décalage horizontal (pan) nécessaire pour maintenir le curseur visible dans une cellule étroite.
    static func cellHorizontalScrollOffset(
        caretOffsetX: CGFloat,
        contentWidth: CGFloat,
        cellClipWidth: CGFloat
    ) -> CGFloat {
        guard contentWidth > cellClipWidth else { return 0 }
        let edgeMargin: CGFloat = min(20, cellClipWidth * 0.25)
        let maxScroll = max(0, contentWidth - cellClipWidth + 4)

        if caretOffsetX <= cellClipWidth - edgeMargin {
            return 0
        }
        return min(maxScroll, caretOffsetX - (cellClipWidth - edgeMargin))
    }

    // MARK: - Rendu graphique

    static func drawTables(in textView: NSTextView, dirtyRect: NSRect) {
        let selectedRange = textView.selectedRange()
        let isEditorFocused = textView.window?.firstResponder === textView
        let activeCaretLocation: Int? = (isEditorFocused && selectedRange.length == 0) ? selectedRange.location : nil
        let caretColor = textView.insertionPointColor ?? ValentinePalette.olivettiRedNS
        let headerDividerColor = ValentinePalette.ruleNS
        let borderColor = ValentinePalette.borderNS
        let headerBgColor = ValentinePalette.tableHeaderFillNS
        let altRowColor = ValentinePalette.tableAlternatingRowNS
        let gridColor = ValentinePalette.tableInnerGridNS
        let cellTextColor = ValentinePalette.textNS

        textView.effectiveAppearance.performAsCurrentDrawingAppearance {
            forEachTableGeometry(in: textView, dirtyRect: dirtyRect) { table, tableRect, lineRects, origin, equalColWidth in
                NSGraphicsContext.saveGraphicsState()
                let clipPath = NSBezierPath(roundedRect: tableRect, xRadius: cornerRadius, yRadius: cornerRadius)
                clipPath.addClip()

                let headerBottomY = (lineRects.first?.maxY ?? tableRect.minY) + origin.y
                let visibleBodyRects = Array(lineRects.dropFirst(2))

                // 1. Fonds, zébrage et séparateurs verticaux
                for colIdx in 0..<table.columnCount {
                    let colStartX = tableRect.minX + (CGFloat(colIdx) * equalColWidth)
                    let colRect = NSRect(
                        x: colStartX,
                        y: tableRect.minY,
                        width: equalColWidth,
                        height: tableRect.height
                    )

                    if headerBottomY > colRect.minY {
                        let colHeaderRect = NSRect(
                            x: colRect.minX,
                            y: colRect.minY,
                            width: colRect.width,
                            height: headerBottomY - colRect.minY
                        )
                        headerBgColor.setFill()
                        colHeaderRect.fill()
                    }

                    for (rowIdx, rect) in visibleBodyRects.enumerated() where rowIdx % 2 == 1 {
                        let cellStripeRect = NSRect(
                            x: colRect.minX,
                            y: rect.minY + origin.y,
                            width: colRect.width,
                            height: rect.height
                        )
                        altRowColor.setFill()
                        cellStripeRect.fill()
                    }

                    if colIdx < table.columnCount - 1 {
                        let rightEdgeX = colRect.maxX
                        gridColor.setFill()
                        let vLine = NSRect(x: round(rightEdgeX), y: colRect.minY, width: 0.5, height: colRect.height)
                        vLine.fill()
                    }
                }

                // 2. Filet horizontal sous l'en-tête et rendu multi-ligne de l'en-tête
                if headerBottomY > tableRect.minY {
                    let dividerRect = NSRect(
                        x: tableRect.minX,
                        y: headerBottomY - 0.5,
                        width: tableRect.width,
                        height: 1.0
                    )
                    headerDividerColor.setFill()
                    dividerRect.fill()

                    drawRowCells(
                        table.headerRow,
                        bandTopY: tableRect.minY,
                        bandHeight: headerBottomY - tableRect.minY,
                        tableStartX: tableRect.minX,
                        equalColWidth: equalColWidth,
                        columnCount: table.columnCount,
                        alignments: table.alignments,
                        font: table.headerFont,
                        textColor: cellTextColor,
                        selectedRange: selectedRange,
                        caretLocation: activeCaretLocation,
                        caretColor: caretColor,
                        isHeaderRow: true
                    )
                }

                // 3. Texte des lignes du corps selon l'alignement de chaque colonne
                for (rowIdx, bodyRow) in table.bodyRows.enumerated() {
                    guard rowIdx < visibleBodyRects.count else { break }
                    let rect = visibleBodyRects[rowIdx]
                    drawRowCells(
                        bodyRow,
                        bandTopY: rect.minY + origin.y,
                        bandHeight: rect.height,
                        tableStartX: tableRect.minX,
                        equalColWidth: equalColWidth,
                        columnCount: table.columnCount,
                        alignments: table.alignments,
                        font: table.regularFont,
                        textColor: cellTextColor,
                        selectedRange: selectedRange,
                        caretLocation: activeCaretLocation,
                        caretColor: caretColor,
                        isHeaderRow: false
                    )
                }

                NSGraphicsContext.restoreGraphicsState()

                // 4. Bordure extérieure arrondie légère (0.5 pt)
                let insetRect = tableRect.insetBy(dx: borderWidth / 2, dy: borderWidth / 2)
                let innerRadius = max(0, cornerRadius - (borderWidth / 2))
                let borderPath = NSBezierPath(roundedRect: insetRect, xRadius: innerRadius, yRadius: innerRadius)
                borderPath.lineWidth = borderWidth
                borderColor.setStroke()
                borderPath.stroke()
            }
        }
    }

    static func drawTableText(in textView: NSTextView, dirtyRect: NSRect) {}

    static func forEachTableGeometry(
        in textView: NSTextView,
        dirtyRect: NSRect?,
        body: (MarkdownTableBlock, NSRect, [NSRect], NSPoint, CGFloat) -> Void
    ) {
        guard let textStorage = textView.textStorage,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer,
              textStorage.length > 0 else {
            return
        }

        let origin = textView.textContainerOrigin
        let linePadding = textContainer.lineFragmentPadding
        let containerWidth = textContainer.size.width

        let searchRange: NSRange
        if let dirtyRect {
            let containerDirtyRect = dirtyRect.offsetBy(dx: -origin.x, dy: -origin.y)
            let visibleGlyphs = layoutManager.glyphRange(
                forBoundingRectWithoutAdditionalLayout: containerDirtyRect,
                in: textContainer
            )
            guard visibleGlyphs.length > 0 else { return }
            let charRange = layoutManager.characterRange(forGlyphRange: visibleGlyphs, actualGlyphRange: nil)
            let start = max(0, charRange.location - 256)
            let end = min(textStorage.length, NSMaxRange(charRange) + 256)
            searchRange = NSRange(location: start, length: end - start)
        } else {
            searchRange = NSRange(location: 0, length: textStorage.length)
        }

        guard searchRange.length > 0 else { return }

        textStorage.enumerateAttribute(.valentineTable, in: searchRange, options: []) { value, tableRange, _ in
            guard let table = value as? MarkdownTableBlock else { return }

            let glyphRange = layoutManager.glyphRange(forCharacterRange: tableRange, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { return }

            var lineRects: [NSRect] = []
            layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, _, _ in
                lineRects.append(lineRect)
            }
            guard !lineRects.isEmpty else { return }

            let quoteInset = CGFloat(min(max(0, table.quoteDepth), 6)) * BlockquoteRenderer.indentPerLevel
            let tableStartX = lineRects.first!.minX + origin.x + linePadding + quoteInset
            let minY = (lineRects.first!.minY + origin.y) - verticalPadding
            let maxY = (lineRects.last!.maxY + origin.y) + verticalPadding
            let tableWidth = max(40, containerWidth - (linePadding * 2) - quoteInset)
            let equalColWidth = tableWidth / CGFloat(max(1, table.columnCount))

            let tableRect = NSRect(
                x: tableStartX,
                y: minY,
                width: tableWidth,
                height: maxY - minY
            )

            if let dirtyRect {
                let margin = ceil(borderWidth) + 2
                guard tableRect.insetBy(dx: -margin, dy: -margin).intersects(dirtyRect) else { return }
            }

            body(table, tableRect, lineRects, origin, equalColWidth)
        }
    }

    static func alignedTextStartX(
        tableStartX: CGFloat,
        colIdx: Int,
        equalColWidth: CGFloat,
        textWidth: CGFloat,
        alignment: MarkdownTableBlock.ColumnAlignment,
        reserveTrailingHandle: Bool
    ) -> CGFloat {
        let trailingPad = reserveTrailingHandle
            ? max(cellHorizontalPadding, activeCellTrailingReserve)
            : cellHorizontalPadding
        let cellInnerLeft = tableStartX + (CGFloat(colIdx) * equalColWidth) + cellHorizontalPadding
        let cellInnerWidth = max(10, equalColWidth - cellHorizontalPadding - trailingPad)
        let clampedTextWidth = min(textWidth, cellInnerWidth)

        switch alignment {
        case .left:
            return cellInnerLeft
        case .center:
            return cellInnerLeft + max(0, (cellInnerWidth - clampedTextWidth) / 2.0)
        case .right:
            return cellInnerLeft + max(0, cellInnerWidth - clampedTextWidth)
        }
    }

    private static func drawRowCells(
            _ row: MarkdownTableBlock.RowLayout,
            bandTopY: CGFloat,
            bandHeight: CGFloat,
            tableStartX: CGFloat,
            equalColWidth: CGFloat,
            columnCount: Int,
            alignments: [MarkdownTableBlock.ColumnAlignment],
            font: NSFont,
            textColor: NSColor,
            selectedRange: NSRange,
            caretLocation: Int?,
            caretColor: NSColor,
            isHeaderRow: Bool
        ) {
            let lineHeight = ceil(font.ascender - font.descender)

            for cell in row.cells where cell.columnIndex < columnCount {
                let colIdx = cell.columnIndex
                let nsCellText = cell.text as NSString

                let cellSelection = NSIntersectionRange(selectedRange, cell.contentRange)
                let hasCellSelection = cellSelection.length > 0 && nsCellText.length > 0

                let cellHitStart = cell.leadingSpacesRange?.location ?? cell.contentRange.location
                let cellHitEnd = cell.trailingSpacesRange.map { NSMaxRange($0) } ?? NSMaxRange(cell.contentRange)

                let isCaretInCell: Bool
                if let caretLocation {
                    if colIdx < columnCount - 1 {
                        isCaretInCell = caretLocation >= cellHitStart && caretLocation < cellHitEnd
                    } else {
                        isCaretInCell = caretLocation >= cellHitStart && caretLocation <= cellHitEnd
                    }
                } else {
                    isCaretInCell = false
                }

                let isCellActive = isCaretInCell || hasCellSelection
                guard !cell.text.isEmpty || isCellActive else { continue }

                let alignment = colIdx < alignments.count ? alignments[colIdx] : .left
                let trailingPad = isCellActive
                    ? max(cellHorizontalPadding, activeCellTrailingReserve)
                    : cellHorizontalPadding
                let cellClipLeft = tableStartX + (CGFloat(colIdx) * equalColWidth) + cellHorizontalPadding
                let cellClipWidth = max(10, equalColWidth - cellHorizontalPadding - trailingPad)

                NSGraphicsContext.saveGraphicsState()
                NSRect(x: cellClipLeft - 2, y: bandTopY, width: cellClipWidth + 4, height: bandHeight).clip()

                if isHeaderRow {
                    let nsAlignment: NSTextAlignment = {
                        switch alignment {
                        case .left: return .left
                        case .center: return .center
                        case .right: return .right
                        }
                    }()
                    let paraStyle = NSMutableParagraphStyle()
                    paraStyle.alignment = nsAlignment
                    paraStyle.lineBreakMode = .byWordWrapping

                    let displayAttr: NSMutableAttributedString
                    let trailingPadCount = max(0, (cell.trailingSpacesRange?.length ?? 0) - 1)
                                        if isCellActive {
                                            let displayText = cell.text + String(repeating: " ", count: trailingPadCount)
                                            displayAttr = NSMutableAttributedString(
                                                string: displayText,
                                                attributes: [
                                                    .font: font,
                                                    .foregroundColor: textColor,
                                                    .paragraphStyle: paraStyle
                                                ]
                                            )
                                        } else {
                        displayAttr = NSMutableAttributedString(attributedString: cell.renderedAttributedText)
                        let fullRange = NSRange(location: 0, length: displayAttr.length)
                        displayAttr.addAttribute(.paragraphStyle, value: paraStyle, range: fullRange)
                        displayAttr.enumerateAttribute(.link, in: fullRange, options: []) { linkValue, subRange, _ in
                            displayAttr.addAttribute(
                                .foregroundColor,
                                value: linkValue == nil ? textColor : ValentinePalette.linkNS,
                                range: subRange
                            )
                        }
                    }

                    let textBounds = displayAttr.boundingRect(
                        with: NSSize(width: cellClipWidth, height: CGFloat.greatestFiniteMagnitude),
                        options: [.usesLineFragmentOrigin, .usesFontLeading]
                    )
                    let textHeight = max(lineHeight, ceil(textBounds.height))
                    let drawY = bandTopY + max(0, (bandHeight - textHeight) / 2.0)
                    let drawRect = NSRect(x: cellClipLeft, y: drawY, width: cellClipWidth, height: textHeight)

                    if isCellActive {
                        let helper = makeWrappedCellLayoutHelper(
                            attributedText: displayAttr,
                            containerWidth: cellClipWidth
                        )

                        if hasCellSelection {
                            let localStart = max(0, cellSelection.location - cell.contentRange.location)
                            let localLen = min(cellSelection.length, max(0, nsCellText.length - localStart))
                            let selCharRange = NSRange(location: localStart, length: localLen)
                            let selGlyphRange = helper.layoutManager.glyphRange(forCharacterRange: selCharRange, actualCharacterRange: nil)
                            helper.layoutManager.enumerateEnclosingRects(
                                forGlyphRange: selGlyphRange,
                                withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                                in: helper.textContainer
                            ) { rect, _ in
                                let highlightRect = NSRect(
                                    x: drawRect.minX + rect.minX - 1.5,
                                    y: drawRect.minY + rect.minY,
                                    width: rect.width + 3,
                                    height: rect.height
                                )
                                let path = NSBezierPath(roundedRect: highlightRect, xRadius: 3, yRadius: 3)
                                ValentinePalette.selectionFillNS.setFill()
                                path.fill()
                            }
                        }

                        displayAttr.draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading])

                        if isCaretInCell, let caretLocation {
                                                    let maxDisplayOffset = nsCellText.length + trailingPadCount
                                                    let localOffset = max(0, min(caretLocation - cell.contentRange.location, maxDisplayOffset))
                                                    let caretRect = wrappedCaretRect(
                                atLocalOffset: localOffset,
                                helper: helper,
                                drawRect: drawRect,
                                alignment: alignment,
                                lineHeight: lineHeight
                            )
                            caretColor.setFill()
                            caretRect.fill()
                        }
                    } else if displayAttr.length > 0 {
                        displayAttr.draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading])
                    }

                    NSGraphicsContext.restoreGraphicsState()
                    continue
                }

                let drawY = bandTopY + max(0, (bandHeight - lineHeight) / 2.0)

                if isCellActive {
                    let rawAttrs: [NSAttributedString.Key: Any] = [
                        .font: font,
                        .foregroundColor: textColor
                    ]
                    let fullRawWidth = nsCellText.length > 0 ? nsCellText.size(withAttributes: rawAttrs).width : 0

                    let rawCaretOffset: Int
                    if let caretLocation {
                        let rawOffset = caretLocation - cell.contentRange.location
                        let trailingPadCount = max(0, (cell.trailingSpacesRange?.length ?? 0) - 1)
                        let maxDisplayOffset = nsCellText.length + trailingPadCount
                        rawCaretOffset = max(0, min(rawOffset, maxDisplayOffset))
                        
                    } else if let dragFocus = TableRenderer.activeDragFocusLocation,
                              dragFocus >= cell.contentRange.location,
                              dragFocus <= NSMaxRange(cell.contentRange) {
                        rawCaretOffset = dragFocus - cell.contentRange.location
                    } else {
                        rawCaretOffset = max(0, min(NSMaxRange(cellSelection) - cell.contentRange.location, nsCellText.length))
                    }

                    let spaceWidth = (" " as NSString).size(withAttributes: rawAttrs).width
                    let clampedTextOffset = min(rawCaretOffset, nsCellText.length)
                    let extraSpaces = max(0, rawCaretOffset - nsCellText.length)
                    let baseOffsetX = clampedTextOffset > 0
                        ? (nsCellText.substring(to: clampedTextOffset) as NSString).size(withAttributes: rawAttrs).width
                        : 0
                    let caretOffsetX = baseOffsetX + (CGFloat(extraSpaces) * spaceWidth)

                    let scrollX = cellHorizontalScrollOffset(
                        caretOffsetX: caretOffsetX,
                        contentWidth: fullRawWidth,
                        cellClipWidth: cellClipWidth
                    )

                    let baseDrawX = (fullRawWidth <= cellClipWidth)
                        ? alignedTextStartX(
                            tableStartX: tableStartX,
                            colIdx: colIdx,
                            equalColWidth: equalColWidth,
                            textWidth: fullRawWidth,
                            alignment: alignment,
                            reserveTrailingHandle: true
                        )
                        : (cellClipLeft - scrollX)

                    if hasCellSelection {
                        let localStart = max(0, cellSelection.location - cell.contentRange.location)
                        let localLen = min(cellSelection.length, max(0, nsCellText.length - localStart))
                        let startX = localStart > 0
                            ? (nsCellText.substring(to: localStart) as NSString).size(withAttributes: rawAttrs).width
                            : 0
                        let selWidth = localLen > 0
                            ? (nsCellText.substring(with: NSRange(location: localStart, length: localLen)) as NSString).size(withAttributes: rawAttrs).width
                            : 0

                        if selWidth > 0 {
                            let highlightRect = NSRect(
                                x: baseDrawX + startX - 1.5,
                                y: drawY,
                                width: selWidth + 3,
                                height: lineHeight
                            )
                            let highlightPath = NSBezierPath(roundedRect: highlightRect, xRadius: 3, yRadius: 3)
                            ValentinePalette.selectionFillNS.setFill()
                            highlightPath.fill()
                        }
                    }

                    if nsCellText.length > 0 {
                        nsCellText.draw(at: NSPoint(x: baseDrawX, y: drawY), withAttributes: rawAttrs)
                    }

                    if isCaretInCell {
                        let caretX = max(cellClipLeft, min(baseDrawX + caretOffsetX, cellClipLeft + cellClipWidth - 1.5))
                        let caretRect = NSRect(x: floor(caretX), y: drawY + 1, width: 1.5, height: max(12, lineHeight - 2))
                        caretColor.setFill()
                        caretRect.fill()
                    }
                } else {
                    let textWidth = cell.text.isEmpty ? 0 : cell.renderedWidth
                    let textDrawX = alignedTextStartX(
                        tableStartX: tableStartX,
                        colIdx: colIdx,
                        equalColWidth: equalColWidth,
                        textWidth: textWidth,
                        alignment: alignment,
                        reserveTrailingHandle: false
                    )

                    let styledCell = NSMutableAttributedString(attributedString: cell.renderedAttributedText)
                    let fullCellRange = NSRange(location: 0, length: styledCell.length)
                    styledCell.enumerateAttribute(.link, in: fullCellRange, options: []) { linkValue, subRange, _ in
                        styledCell.addAttribute(
                            .foregroundColor,
                            value: linkValue == nil ? textColor : ValentinePalette.linkNS,
                            range: subRange
                        )
                    }

                    if styledCell.length > 0 {
                        styledCell.draw(at: NSPoint(x: textDrawX, y: drawY))
                    }
                }

                NSGraphicsContext.restoreGraphicsState()
            }
        }

    // MARK: - Helpers de mise en page multi-ligne pour l'en-tête

    struct WrappedCellLayoutHelper {
        let storage: NSTextStorage
        let layoutManager: NSLayoutManager
        let textContainer: NSTextContainer
    }

    static func makeWrappedCellLayoutHelper(
        attributedText: NSAttributedString,
        containerWidth: CGFloat
    ) -> WrappedCellLayoutHelper {
        let storage = NSTextStorage(attributedString: attributedText)
        let layoutManager = NSLayoutManager()
        let textContainer = NSTextContainer(size: NSSize(width: max(10, containerWidth), height: CGFloat.greatestFiniteMagnitude))
        textContainer.lineFragmentPadding = 0
        layoutManager.addTextContainer(textContainer)
        storage.addLayoutManager(layoutManager)
        layoutManager.ensureLayout(for: textContainer)
        return WrappedCellLayoutHelper(storage: storage, layoutManager: layoutManager, textContainer: textContainer)
    }

    private static func wrappedCaretRect(
        atLocalOffset localOffset: Int,
        helper: WrappedCellLayoutHelper,
        drawRect: NSRect,
        alignment: MarkdownTableBlock.ColumnAlignment,
        lineHeight: CGFloat
    ) -> NSRect {
        let length = helper.storage.length
        if length == 0 {
            let startX: CGFloat
            switch alignment {
            case .left: startX = drawRect.minX
            case .center: startX = drawRect.midX
            case .right: startX = drawRect.maxX - 2
            }
            return NSRect(x: round(startX), y: drawRect.minY + 1, width: 1.5, height: max(12, lineHeight - 2))
        }

        if localOffset >= length {
            let lastGlyph = max(0, helper.layoutManager.numberOfGlyphs - 1)
            let fragRect = helper.layoutManager.lineFragmentUsedRect(forGlyphAt: lastGlyph, effectiveRange: nil)
            let caretX = min(drawRect.maxX - 1.5, drawRect.minX + fragRect.maxX + 1)
            return NSRect(x: round(caretX), y: drawRect.minY + fragRect.minY + 1, width: 1.5, height: max(12, fragRect.height - 2))
        }

        let glyphIndex = helper.layoutManager.glyphIndexForCharacter(at: localOffset)
        let lineFrag = helper.layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        let glyphLoc = helper.layoutManager.location(forGlyphAt: glyphIndex)
        let caretX = min(drawRect.maxX - 1.5, drawRect.minX + glyphLoc.x)
        return NSRect(x: round(caretX), y: drawRect.minY + lineFrag.minY + 1, width: 1.5, height: max(12, lineFrag.height - 2))
    }

    // MARK: - Construction de lignes et parsing

    private nonisolated static func buildRowLayout(
        lineRange: NSRange,
        quotePrefixLength: Int = 0,
        nsText: NSString,
        expectedColumns: Int,
        font: NSFont,
        editorColumnWidth: CGFloat = defaultEditorColumnWidth,
        quoteDepth: Int = 0
    ) -> MarkdownTableBlock.RowLayout? {
        let lineString = nsText.substring(with: lineRange) as NSString
        var contentEnd = lineString.length
        while contentEnd > quotePrefixLength {
            let ch = lineString.character(at: contentEnd - 1)
            if ch == 10 || ch == 13 {
                contentEnd -= 1
            } else {
                break
            }
        }

        let allPipePositions = unescapedPipePositions(in: lineString, upTo: contentEnd)
        let pipePositions = allPipePositions.filter { $0 >= quotePrefixLength }
        guard !pipePositions.isEmpty else { return nil }

        struct RawColumnBounds {
            let leadingPipeLocal: Int?
            let cellStartLocal: Int
            let cellEndLocal: Int
            let trailingPipeLocal: Int?
        }

        var rawColumns: [RawColumnBounds] = []
        let firstPipe = pipePositions.first!
        let hasLeadingPipe = firstPipe == quotePrefixLength ||
            lineString.substring(with: NSRange(location: quotePrefixLength, length: firstPipe - quotePrefixLength))
                .trimmingCharacters(in: .whitespaces).isEmpty

        if hasLeadingPipe {
            for i in 0..<pipePositions.count {
                let openPipe = pipePositions[i]
                let hasClosePipe = (i + 1) < pipePositions.count
                if !hasClosePipe {
                    let tail = lineString.substring(with: NSRange(location: openPipe + 1, length: contentEnd - (openPipe + 1)))
                    if tail.trimmingCharacters(in: .whitespaces).isEmpty {
                        break
                    }
                }
                let closePipe = hasClosePipe ? pipePositions[i + 1] : nil
                let endLocal = closePipe ?? contentEnd
                rawColumns.append(RawColumnBounds(
                    leadingPipeLocal: openPipe,
                    cellStartLocal: openPipe + 1,
                    cellEndLocal: endLocal,
                    trailingPipeLocal: closePipe
                ))
            }
        } else {
            var currentStart = quotePrefixLength
            for (i, pipePos) in pipePositions.enumerated() {
                rawColumns.append(RawColumnBounds(
                    leadingPipeLocal: i == 0 ? nil : pipePositions[i - 1],
                    cellStartLocal: currentStart,
                    cellEndLocal: pipePos,
                    trailingPipeLocal: pipePos
                ))
                currentStart = pipePos + 1
            }
            if currentStart < contentEnd {
                let tail = lineString.substring(with: NSRange(location: currentStart, length: contentEnd - currentStart))
                if !tail.trimmingCharacters(in: .whitespaces).isEmpty {
                    rawColumns.append(RawColumnBounds(
                        leadingPipeLocal: pipePositions.last,
                        cellStartLocal: currentStart,
                        cellEndLocal: contentEnd,
                        trailingPipeLocal: nil
                    ))
                }
            }
        }

        guard rawColumns.count == expectedColumns else { return nil }

        let quoteInset = CGFloat(min(max(0, quoteDepth), 6)) * BlockquoteRenderer.indentPerLevel
        let effectiveWidth = max(40, editorColumnWidth - quoteInset)
        let equalColWidth = effectiveWidth / CGFloat(max(1, expectedColumns))
        let trailingPad = max(cellHorizontalPadding, activeCellTrailingReserve)
        let innerWidth = max(24, equalColWidth - cellHorizontalPadding - trailingPad)
        let baseLineHeight = ceil(font.ascender - font.descender + font.leading)
        let measureSize = NSSize(width: innerWidth, height: CGFloat.greatestFiniteMagnitude)

        var cells: [MarkdownTableBlock.CellSpan] = []

        for (colIdx, raw) in rawColumns.enumerated() {
            var trimmedStart = raw.cellStartLocal
            var trimmedEnd = raw.cellEndLocal
            while trimmedStart < trimmedEnd && lineString.character(at: trimmedStart) == 32 {
                trimmedStart += 1
            }
            while trimmedEnd > trimmedStart && lineString.character(at: trimmedEnd - 1) == 32 {
                trimmedEnd -= 1
            }

            if trimmedStart == trimmedEnd && (raw.cellEndLocal - raw.cellStartLocal) >= 2 {
                trimmedStart = raw.cellStartLocal + 1
                trimmedEnd = trimmedStart
            }

            let leadingPipeRange: NSRange? = raw.leadingPipeLocal.map {
                NSRange(location: lineRange.location + $0, length: 1)
            }

            let spacesStart: Int? = raw.leadingPipeLocal.map { $0 + 1 }
            let leadingSpacesRange: NSRange? = spacesStart.flatMap { start in
                let len = trimmedStart - start
                return len > 0 ? NSRange(location: lineRange.location + start, length: len) : nil
            }

            let contentRange = NSRange(
                location: lineRange.location + trimmedStart,
                length: max(0, trimmedEnd - trimmedStart)
            )

            let trailingSpacesLen = raw.cellEndLocal - trimmedEnd
            let trailingSpacesRange: NSRange? = trailingSpacesLen > 0
                ? NSRange(location: lineRange.location + trimmedEnd, length: trailingSpacesLen)
                : nil

            let trailingPipeRange: NSRange? = raw.trailingPipeLocal.map {
                NSRange(location: lineRange.location + $0, length: 1)
            }

            let cellText = contentRange.length > 0 ? nsText.substring(with: contentRange) : ""
            let rendered = renderCellInlineMarkdown(cellText, baseFont: font)
            let renderedWidth = rendered.attributed.size().width

            let wrappedHeight: CGFloat
            if cellText.isEmpty {
                wrappedHeight = baseLineHeight
            } else {
                let rawH = (cellText as NSString).boundingRect(
                    with: measureSize,
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: [.font: font]
                ).height
                let styledH = rendered.attributed.boundingRect(
                    with: measureSize,
                    options: [.usesLineFragmentOrigin, .usesFontLeading]
                ).height
                wrappedHeight = max(baseLineHeight, ceil(max(rawH, styledH)))
            }

            cells.append(MarkdownTableBlock.CellSpan(
                columnIndex: colIdx,
                text: cellText,
                renderedAttributedText: rendered.attributed,
                rawToRenderedOffsets: rendered.rawToRenderedOffsets,
                leadingPipeRange: leadingPipeRange,
                leadingSpacesRange: leadingSpacesRange,
                contentRange: contentRange,
                trailingSpacesRange: trailingSpacesRange,
                trailingPipeRange: trailingPipeRange,
                renderedWidth: renderedWidth,
                wrappedHeight: wrappedHeight
            ))
        }

        return MarkdownTableBlock.RowLayout(lineRange: lineRange, cells: cells)
    }

    nonisolated static func unescapedPipePositions(in lineString: NSString, upTo contentEnd: Int) -> [Int] {
        var positions: [Int] = []
        var idx = 0
        var inBackticks = false
        var backtickRunLength = 0

        while idx < contentEnd {
            let ch = lineString.character(at: idx)

            if ch == 92 && !inBackticks { // '\'
                idx += 2
                continue
            }

            if ch == 96 { // '`'
                var run = 1
                while idx + run < contentEnd && lineString.character(at: idx + run) == 96 {
                    run += 1
                }
                if !inBackticks {
                    inBackticks = true
                    backtickRunLength = run
                } else if run == backtickRunLength {
                    inBackticks = false
                    backtickRunLength = 0
                }
                idx += run
                continue
            }

            if ch == 124 && !inBackticks { // '|'
                positions.append(idx)
            }
            idx += 1
        }

        return positions
    }
    
    private nonisolated static func makeCellFont(
            baseFont: NSFont,
            size: CGFloat,
            isBold: Bool,
            italic: Bool
        ) -> NSFont {
            var resolved = baseFont
            if isBold && !resolved.fontDescriptor.symbolicTraits.contains(.bold) {
                resolved = NSFontManager.shared.convert(resolved, toHaveTrait: .boldFontMask)
            }
            guard italic else { return resolved }

            let converted = NSFontManager.shared.convert(resolved, toHaveTrait: .italicFontMask)
            if converted.fontDescriptor.symbolicTraits.contains(.italic) {
                return converted
            }

            // Fallback oblique synthétique pour PT Mono (~14°)
            let obliqueness: CGFloat = 0.25
            let matrix = AffineTransform(
                m11: size,
                m12: 0,
                m21: obliqueness * size,
                m22: size,
                tX: 0,
                tY: 0
            )
            let descriptor = resolved.fontDescriptor.withMatrix(matrix)
            return NSFont(descriptor: descriptor, size: 0) ?? resolved
        }

    private nonisolated static func renderCellInlineMarkdown(
        _ rawText: String,
        baseFont: NSFont
    ) -> (attributed: NSAttributedString, rawToRenderedOffsets: [Int]) {
        let nsRaw = rawText as NSString
        let length = nsRaw.length
        var rawToRendered = Array(repeating: 0, count: length + 1)

        guard length > 0 else {
            return (NSAttributedString(string: ""), rawToRendered)
        }

        let size = baseFont.pointSize
        let boldFont = makeCellFont(baseFont: baseFont, size: size, isBold: true, italic: false)
        let italicFont = makeCellFont(baseFont: baseFont, size: size, isBold: false, italic: true)
        let boldItalicFont = makeCellFont(baseFont: baseFont, size: size, isBold: true, italic: true)
        let monoFont = NSFont.monospacedSystemFont(ofSize: max(10, size - 1), weight: .regular)

        let cleanChars = NSMutableString()
        var isCodeChar: [Bool] = []
        var idx = 0
        var inCode = false
        var codeFenceLen = 0

        while idx < length {
            let ch = nsRaw.character(at: idx)
            rawToRendered[idx] = cleanChars.length

            if ch == 96 { // '`'
                var run = 1
                while idx + run < length && nsRaw.character(at: idx + run) == 96 {
                    run += 1
                }
                if !inCode {
                    let remaining = nsRaw.substring(from: idx + run)
                    let closingToken = String(repeating: "`", count: run)
                    if remaining.contains(closingToken) {
                        inCode = true
                        codeFenceLen = run
                        for offset in 0..<run { rawToRendered[idx + offset] = cleanChars.length }
                        idx += run
                        continue
                    }
                } else if run == codeFenceLen {
                    inCode = false
                    codeFenceLen = 0
                    for offset in 0..<run { rawToRendered[idx + offset] = cleanChars.length }
                    idx += run
                    continue
                }
            }

            if ch == 92 && !inCode && idx + 1 < length {
                let nextCh = nsRaw.character(at: idx + 1)
                if isASCIIPunctuation(nextCh) {
                    rawToRendered[idx] = cleanChars.length
                    rawToRendered[idx + 1] = cleanChars.length
                    cleanChars.appendFormat("%C", nextCh)
                    isCodeChar.append(false)
                    idx += 2
                    continue
                }
            }

            cleanChars.appendFormat("%C", ch)
            isCodeChar.append(inCode)
            idx += 1
        }
        rawToRendered[length] = cleanChars.length

        let result = NSMutableAttributedString(
            string: cleanChars as String,
            attributes: [.font: baseFont]
        )

        var pos = 0
        while pos < isCodeChar.count {
            if isCodeChar[pos] {
                var end = pos
                while end < isCodeChar.count && isCodeChar[end] { end += 1 }
                let codeRange = NSRange(location: pos, length: end - pos)
                result.addAttributes([
                    .font: monoFont,
                    .backgroundColor: NSColor.labelColor.withAlphaComponent(0.08)
                ], range: codeRange)
                pos = end
            } else {
                pos += 1
            }
        }

        let currentStr = result.string as NSString
        let linkMatches = linkRegex.matches(in: result.string, range: NSRange(location: 0, length: currentStr.length))

        for match in linkMatches.reversed() {
            let fullRange = match.range(at: 0)
            let labelRange = match.range(at: 1)
            let urlRange = match.range(at: 2)

            guard fullRange.location < isCodeChar.count,
                  !isCodeChar[fullRange.location] else { continue }

            let labelText = currentStr.substring(with: labelRange)
            let urlString = currentStr.substring(with: urlRange)

            let replacement = NSMutableAttributedString(
                attributedString: result.attributedSubstring(from: labelRange)
            )
            var linkAttrs: [NSAttributedString.Key: Any] = [
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .foregroundColor: NSColor.controlAccentColor
            ]
            if let url = URL(string: urlString) {
                linkAttrs[.link] = url
            } else {
                linkAttrs[.link] = urlString
            }
            replacement.addAttributes(linkAttrs, range: NSRange(location: 0, length: replacement.length))

            result.replaceCharacters(in: fullRange, with: replacement)

            let prefixLen = labelRange.location - fullRange.location
            let suffixLen = NSMaxRange(fullRange) - NSMaxRange(labelRange)
            let totalRemoved = prefixLen + suffixLen

            for rIdx in 0..<rawToRendered.count {
                let mapped = rawToRendered[rIdx]
                if mapped > labelRange.location && mapped <= NSMaxRange(labelRange) {
                    rawToRendered[rIdx] = mapped - prefixLen
                } else if mapped > NSMaxRange(labelRange) {
                    rawToRendered[rIdx] = max(fullRange.location, mapped - totalRemoved)
                }
            }

            if fullRange.location + prefixLen <= isCodeChar.count {
                isCodeChar.removeSubrange(fullRange.location..<(fullRange.location + prefixLen))
            }
            let suffixStart = fullRange.location + labelText.utf16.count
            if suffixStart + suffixLen <= isCodeChar.count {
                isCodeChar.removeSubrange(suffixStart..<(suffixStart + suffixLen))
            }
        }

        let patterns: [(NSRegularExpression, NSFont?, Bool)] = [
            (boldItalicStarRegex, boldItalicFont, false),
            (boldItalicUnderRegex, boldItalicFont, false),
            (boldStarRegex, boldFont, false),
            (boldUnderRegex, boldFont, false),
            (italicStarRegex, italicFont, false),
            (italicUnderRegex, italicFont, false),
            (strikethroughRegex, nil, true)
        ]

        for (regex, targetFont, isStrikethrough) in patterns {
            let stepStr = result.string as NSString
            let matches = regex.matches(in: result.string, range: NSRange(location: 0, length: stepStr.length))

            for match in matches.reversed() {
                let fullRange = match.range(at: 0)
                let innerRange = match.range(at: 1)
                guard fullRange.location < isCodeChar.count,
                      !isCodeChar[fullRange.location] else { continue }

                let innerText = stepStr.substring(with: innerRange)
                let replacement = NSMutableAttributedString(
                    attributedString: result.attributedSubstring(from: innerRange)
                )
                if let targetFont {
                    replacement.addAttribute(.font, value: targetFont, range: NSRange(location: 0, length: replacement.length))
                }
                if isStrikethrough {
                    replacement.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: 0, length: replacement.length))
                }

                result.replaceCharacters(in: fullRange, with: replacement)

                let removedCount = fullRange.length - innerText.utf16.count
                let prefixDelimiters = innerRange.location - fullRange.location
                let suffixDelimiters = removedCount - prefixDelimiters

                for rIdx in 0..<rawToRendered.count {
                    let mapped = rawToRendered[rIdx]
                    if mapped > innerRange.location && mapped <= NSMaxRange(innerRange) {
                        rawToRendered[rIdx] = mapped - prefixDelimiters
                    } else if mapped > NSMaxRange(innerRange) {
                        rawToRendered[rIdx] = max(fullRange.location, mapped - removedCount)
                    }
                }
                if fullRange.location + prefixDelimiters <= isCodeChar.count {
                    isCodeChar.removeSubrange(fullRange.location..<(fullRange.location + prefixDelimiters))
                }
                let suffixStart = fullRange.location + innerText.utf16.count
                if suffixStart + suffixDelimiters <= isCodeChar.count {
                    isCodeChar.removeSubrange(suffixStart..<(suffixStart + suffixDelimiters))
                }
            }
        }

        return (result, rawToRendered)
    }

    private nonisolated static func isASCIIPunctuation(_ ch: unichar) -> Bool {
        return (ch >= 33 && ch <= 47) ||
               (ch >= 58 && ch <= 64) ||
               (ch >= 91 && ch <= 96) ||
               (ch >= 123 && ch <= 126)
    }

    private nonisolated static func parseRawCells(from rawLine: String) -> [String] {
        var trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("|") else { return [] }
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        return trimmed
            .components(separatedBy: "|")
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private nonisolated static func isValidSeparatorRow(_ cells: [String]) -> Bool {
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            let range = NSRange(location: 0, length: (cell as NSString).length)
            return separatorCellRegex.firstMatch(in: cell, range: range) != nil
        }
    }

    private nonisolated static func parseAlignment(_ cell: String) -> MarkdownTableBlock.ColumnAlignment {
        let startsWithColon = cell.hasPrefix(":")
        let endsWithColon = cell.hasSuffix(":")
        if startsWithColon && endsWithColon { return .center }
        if endsWithColon { return .right }
        return .left
    }
}
