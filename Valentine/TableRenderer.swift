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

struct MarkdownTableBlock {
    enum ColumnAlignment: Sendable, Equatable {
        case left
        case center
        case right
    }

    struct CellSpan {
        let columnIndex: Int
        let text: String
        let leadingPipeRange: NSRange?
        let leadingSpacesRange: NSRange?
        let contentRange: NSRange
        let trailingSpacesRange: NSRange?
        let trailingPipeRange: NSRange?
        let renderedWidth: CGFloat
    }

    struct RowLayout {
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

    nonisolated var columnWidth: CGFloat {
        guard columnCount > 0 else { return 0 }
        return max(40, editorColumnWidth) / CGFloat(columnCount)
    }

    nonisolated func columnOffsetX(at index: Int) -> CGFloat {
        guard index > 0 else { return 0 }
        return CGFloat(min(index, columnCount)) * columnWidth
    }
}

enum TableRenderer {
    static let borderColor = NSColor.labelColor.withAlphaComponent(0.16)
    static let headerDividerColor = NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.75)
    static let innerGridColor = NSColor.separatorColor.withAlphaComponent(0.28)
    static let headerBackgroundColor = NSColor.labelColor.withAlphaComponent(0.06)
    static let alternatingRowColor = NSColor.labelColor.withAlphaComponent(0.025)

    static let cornerRadius: CGFloat = 6
    static let borderWidth: CGFloat = 0.5
    static let verticalPadding: CGFloat = 4
    nonisolated static let cellHorizontalPadding: CGFloat = 14
    nonisolated static let activeCellTrailingReserve: CGFloat = 24
    nonisolated static let defaultEditorColumnWidth: CGFloat = 680

    private nonisolated static let separatorCellRegex = try! NSRegularExpression(pattern: #"^:?-{3,}:?$"#)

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
            // Court-circuit sans allocation de chaîne si la ligne d'en-tête ou de séparation n'a pas de '|'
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

            let sepCells = parseRawCells(from: nsText.substring(with: sepRange))
            guard sepCells.count >= 2, isValidSeparatorRow(sepCells) else {
                index += 1
                continue
            }

            let columnCount = sepCells.count
            guard let headerRow = buildRowLayout(
                lineRange: headerRange,
                nsText: nsText,
                expectedColumns: columnCount,
                font: headerFont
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
                guard let bodyRow = buildRowLayout(
                    lineRange: candidateRange,
                    nsText: nsText,
                    expectedColumns: columnCount,
                    font: regularFont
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
                    editorColumnWidth: editorColumnWidth
                )
            )

            index = nextIndex
        }

        return tables
    }

    private nonisolated static func rangeContainsPipe(_ range: NSRange, in nsText: NSString) -> Bool {
        let end = NSMaxRange(range)
        for idx in range.location..<end where nsText.character(at: idx) == 124 {
            return true
        }
        return false
    }

    nonisolated static func makeParagraphStyle(lineSpacing: CGFloat) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing + 4
        style.lineBreakMode = .byClipping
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
    }

    nonisolated static func pipeCharacterRanges(in lineRange: NSRange, nsText: NSString) -> [NSRange] {
        let lineString = nsText.substring(with: lineRange) as NSString
        var ranges: [NSRange] = []
        for idx in 0..<lineString.length where lineString.character(at: idx) == 124 {
            ranges.append(NSRange(location: lineRange.location + idx, length: 1))
        }
        return ranges
    }

    static func lineEndsWithNewline(_ lineRange: NSRange, in nsString: NSString) -> Bool {
        guard lineRange.length > 0, NSMaxRange(lineRange) <= nsString.length else { return false }
        let lastChar = nsString.character(at: NSMaxRange(lineRange) - 1)
        return lastChar == 10 || lastChar == 13
    }

    // MARK: - Rendu graphique

    static func drawTables(in textView: NSTextView, dirtyRect: NSRect) {
        let selectedRange = textView.selectedRange()
        let isEditorFocused = textView.window?.firstResponder === textView
        let activeCaretLocation: Int? = (isEditorFocused && selectedRange.length == 0) ? selectedRange.location : nil
        let snapshot = ValentineTypographySettings.shared.snapshot
        let caretColor = textView.insertionPointColor ?? snapshot.insertionPointColor
        let headerDividerColor = snapshot.ruleColor
        let borderColor = snapshot.borderColor
        let headerBgColor = snapshot.tableHeaderFillColor
        let altRowColor = snapshot.tableAlternatingRowColor
        let gridColor = snapshot.tableInnerGridColor
        let cellTextColor = snapshot.textColor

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

                // 2. Filet horizontal sous l'en-tête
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
                        caretColor: caretColor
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
                        caretColor: caretColor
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

            let tableStartX = lineRects.first!.minX + origin.x + linePadding
            let minY = (lineRects.first!.minY + origin.y) - verticalPadding
            let maxY = (lineRects.last!.maxY + origin.y) + verticalPadding
            let tableWidth = max(40, containerWidth - (linePadding * 2))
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
        caretColor: NSColor
    ) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor
        ]
        let lineHeight = ceil(font.ascender - font.descender)

        for cell in row.cells where cell.columnIndex < columnCount {
            let colIdx = cell.columnIndex
            let nsCellText = cell.text as NSString

            let cellSelection = NSIntersectionRange(selectedRange, cell.contentRange)
            let hasCellSelection = cellSelection.length > 0 && nsCellText.length > 0

            let isCaretInCell: Bool
            if let caretLocation {
                isCaretInCell = caretLocation >= cell.contentRange.location && caretLocation <= NSMaxRange(cell.contentRange)
            } else {
                isCaretInCell = false
            }

            let isCellActive = isCaretInCell || hasCellSelection
            guard !cell.text.isEmpty || isCellActive else { continue }

            // Réutilise `cell.renderedWidth` déjà calculé lors du parsing
            let textWidth = cell.text.isEmpty ? 0 : cell.renderedWidth
            let alignment = colIdx < alignments.count ? alignments[colIdx] : .left
            let trailingPad = isCellActive
                ? max(cellHorizontalPadding, activeCellTrailingReserve)
                : cellHorizontalPadding
            let cellClipLeft = tableStartX + (CGFloat(colIdx) * equalColWidth) + cellHorizontalPadding
            let cellClipWidth = max(10, equalColWidth - cellHorizontalPadding - trailingPad)

            let textDrawX = alignedTextStartX(
                tableStartX: tableStartX,
                colIdx: colIdx,
                equalColWidth: equalColWidth,
                textWidth: textWidth,
                alignment: alignment,
                reserveTrailingHandle: isCellActive
            )
            let drawY = bandTopY + max(0, (bandHeight - lineHeight) / 2.0)

            NSGraphicsContext.saveGraphicsState()
            NSRect(x: cellClipLeft - 2, y: bandTopY, width: cellClipWidth + 4, height: bandHeight).clip()

            if hasCellSelection {
                let localStart = max(0, cellSelection.location - cell.contentRange.location)
                let localLength = min(cellSelection.length, max(0, nsCellText.length - localStart))
                let prefixWidth = localStart > 0
                    ? (nsCellText.substring(to: localStart) as NSString).size(withAttributes: attrs).width
                    : 0
                let selWidth = localLength > 0
                    ? (nsCellText.substring(with: NSRange(location: localStart, length: localLength)) as NSString).size(withAttributes: attrs).width
                    : 0

                if selWidth > 0 {
                    let highlightRect = NSRect(
                        x: textDrawX + prefixWidth - 1.5,
                        y: drawY,
                        width: selWidth + 3,
                        height: lineHeight
                    )
                    let highlightPath = NSBezierPath(roundedRect: highlightRect, xRadius: 3, yRadius: 3)
                    NSColor.selectedTextBackgroundColor.setFill()
                    highlightPath.fill()
                }
            }

            if !cell.text.isEmpty {
                nsCellText.draw(at: NSPoint(x: textDrawX, y: drawY), withAttributes: attrs)
            }

            if isCaretInCell {
                let caretX = min(textDrawX + textWidth + 1, cellClipLeft + cellClipWidth)
                let caretRect = NSRect(x: round(caretX), y: drawY + 1, width: 1.5, height: max(12, lineHeight - 2))
                caretColor.setFill()
                caretRect.fill()
            }

            NSGraphicsContext.restoreGraphicsState()
        }
    }

    // MARK: - Construction de lignes et parsing

    private nonisolated static func buildRowLayout(
        lineRange: NSRange,
        nsText: NSString,
        expectedColumns: Int,
        font: NSFont
    ) -> MarkdownTableBlock.RowLayout? {
        let lineString = nsText.substring(with: lineRange) as NSString
        var contentEnd = lineString.length
        while contentEnd > 0 {
            let ch = lineString.character(at: contentEnd - 1)
            if ch == 10 || ch == 13 {
                contentEnd -= 1
            } else {
                break
            }
        }

        var pipePositions: [Int] = []
        for idx in 0..<contentEnd where lineString.character(at: idx) == 124 {
            pipePositions.append(idx)
        }
        guard !pipePositions.isEmpty else { return nil }

        struct RawColumnBounds {
            let leadingPipeLocal: Int?
            let cellStartLocal: Int
            let cellEndLocal: Int
            let trailingPipeLocal: Int?
        }

        var rawColumns: [RawColumnBounds] = []
        let hasLeadingPipe = pipePositions.first == 0 ||
            lineString.substring(with: NSRange(location: 0, length: pipePositions.first!)).trimmingCharacters(in: .whitespaces).isEmpty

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
            var currentStart = 0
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

        let fontAttrs: [NSAttributedString.Key: Any] = [.font: font]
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
            let renderedWidth = (cellText as NSString).size(withAttributes: fontAttrs).width

            cells.append(MarkdownTableBlock.CellSpan(
                columnIndex: colIdx,
                text: cellText,
                leadingPipeRange: leadingPipeRange,
                leadingSpacesRange: leadingSpacesRange,
                contentRange: contentRange,
                trailingSpacesRange: trailingSpacesRange,
                trailingPipeRange: trailingPipeRange,
                renderedWidth: renderedWidth
            ))
        }

        return MarkdownTableBlock.RowLayout(lineRange: lineRange, cells: cells)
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
