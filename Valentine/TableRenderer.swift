import AppKit

extension NSAttributedString.Key {
    static let valentineTable = NSAttributedString.Key("ValentineTable")
}

enum TableNavigationAction {
    case nextCell
    case previousCell
    case newRowOrExit
}

struct MarkdownTableBlock {
    enum ColumnAlignment: Sendable {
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
        var location = 0
        while location < totalLength {
            let lineRange = nsText.lineRange(for: NSRange(location: location, length: 0))
            lineRanges.append(lineRange)
            location = NSMaxRange(lineRange)
        }

        var tables: [MarkdownTableBlock] = []
        var index = 0

        while index + 1 < lineRanges.count {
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
                let candidateRange = lineRanges[nextIndex]
                if excludedRanges.contains(where: { NSIntersectionRange($0, candidateRange).length > 0 }) {
                    break
                }
                let rawLine = nsText.substring(with: candidateRange)
                let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, trimmed.contains("|") else {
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

    nonisolated static func makeParagraphStyle(lineSpacing: CGFloat) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing + 4
        style.lineBreakMode = .byClipping
        return style
    }

    nonisolated static func applyRowLayout(
        _ row: MarkdownTableBlock.RowLayout,
        table: MarkdownTableBlock,
        to textStorage: NSTextStorage,
        hiddenMarkerFont: NSFont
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

    /// Renvoie la position d'insertion juste derrière le dernier caractère de la cellule cliquée.
    static func insertionLocation(forClickAt point: NSPoint, in textView: NSTextView) -> Int? {
        var resolvedLocation: Int?

        forEachTableGeometry(in: textView, dirtyRect: nil) { table, tableRect, lineRects, origin, equalColWidth in
            guard resolvedLocation == nil, tableRect.contains(point) else { return }

            let relativeX = point.x - tableRect.minX
            let colIdx = min(max(0, Int(floor(relativeX / equalColWidth))), max(0, table.columnCount - 1))

            let headerBottomY = (lineRects.first?.maxY ?? tableRect.minY) + origin.y
            let visibleBodyRects = Array(lineRects.dropFirst(2))

            let targetRow: MarkdownTableBlock.RowLayout?
            if point.y < headerBottomY || visibleBodyRects.isEmpty || table.bodyRows.isEmpty {
                targetRow = table.headerRow
            } else {
                var matchedRow: MarkdownTableBlock.RowLayout?
                for (rowIdx, rect) in visibleBodyRects.enumerated() {
                    guard rowIdx < table.bodyRows.count else { break }
                    let rowTop = rowIdx == 0 ? headerBottomY : (rect.minY + origin.y)
                    let rowBottom = rowIdx == visibleBodyRects.count - 1 ? tableRect.maxY : (rect.maxY + origin.y)
                    if point.y >= rowTop && point.y <= rowBottom {
                        matchedRow = table.bodyRows[rowIdx]
                        break
                    }
                }
                targetRow = matchedRow ?? table.bodyRows.last
            }

            if let cell = targetRow?.cells.first(where: { $0.columnIndex == colIdx }) {
                resolvedLocation = NSMaxRange(cell.contentRange)
            }
        }

        return resolvedLocation
    }

    /// Renvoie la plage du mot double-cliqué à l'intérieur de la cellule visuelle.
    static func selectionRange(forDoubleClickAt point: NSPoint, in textView: NSTextView) -> NSRange? {
        var resolvedRange: NSRange?

        forEachTableGeometry(in: textView, dirtyRect: nil) { table, tableRect, lineRects, origin, equalColWidth in
            guard resolvedRange == nil, tableRect.contains(point) else { return }

            let relativeX = point.x - tableRect.minX
            let colIdx = min(max(0, Int(floor(relativeX / equalColWidth))), max(0, table.columnCount - 1))

            let headerBottomY = (lineRects.first?.maxY ?? tableRect.minY) + origin.y
            let visibleBodyRects = Array(lineRects.dropFirst(2))

            let isHeader: Bool
            let targetRow: MarkdownTableBlock.RowLayout?
            if point.y < headerBottomY || visibleBodyRects.isEmpty || table.bodyRows.isEmpty {
                isHeader = true
                targetRow = table.headerRow
            } else {
                isHeader = false
                var matchedRow: MarkdownTableBlock.RowLayout?
                for (rowIdx, rect) in visibleBodyRects.enumerated() {
                    guard rowIdx < table.bodyRows.count else { break }
                    let rowTop = rowIdx == 0 ? headerBottomY : (rect.minY + origin.y)
                    let rowBottom = rowIdx == visibleBodyRects.count - 1 ? tableRect.maxY : (rect.maxY + origin.y)
                    if point.y >= rowTop && point.y <= rowBottom {
                        matchedRow = table.bodyRows[rowIdx]
                        break
                    }
                }
                targetRow = matchedRow ?? table.bodyRows.last
            }

            guard let cell = targetRow?.cells.first(where: { $0.columnIndex == colIdx }) else { return }
            let nsCellText = cell.text as NSString
            guard nsCellText.length > 0 else {
                resolvedRange = NSRange(location: cell.contentRange.location, length: 0)
                return
            }

            let font = isHeader ? table.headerFont : table.regularFont
            let attrs: [NSAttributedString.Key: Any] = [.font: font]
            let cellInnerLeft = tableRect.minX + (CGFloat(colIdx) * equalColWidth) + cellHorizontalPadding
            let clickOffsetX = max(0, point.x - cellInnerLeft)

            var clickedCharIndex = nsCellText.length - 1
            for idx in 0..<nsCellText.length {
                let prefixWidth = (nsCellText.substring(to: idx + 1) as NSString).size(withAttributes: attrs).width
                if prefixWidth >= clickOffsetX {
                    clickedCharIndex = idx
                    break
                }
            }

            var matchedWordRange: NSRange?
            nsCellText.enumerateSubstrings(
                in: NSRange(location: 0, length: nsCellText.length),
                options: [.byWords, .substringNotRequired]
            ) { _, wordRange, _, stop in
                if clickedCharIndex >= wordRange.location && clickedCharIndex < NSMaxRange(wordRange) {
                    matchedWordRange = wordRange
                    stop.pointee = true
                }
            }

            let localRange = matchedWordRange ?? NSRange(location: 0, length: nsCellText.length)
            resolvedRange = NSRange(
                location: cell.contentRange.location + localRange.location,
                length: localRange.length
            )
        }

        return resolvedRange
    }

    /// Renvoie le rectangle visuel d'une sélection dans un tableau (dans les coordonnées de `textView`).
    static func visualSelectionRect(for selectedRange: NSRange, in textView: NSTextView) -> NSRect? {
        guard selectedRange.length > 0 else { return nil }
        var resolvedRect: NSRect?

        forEachTableGeometry(in: textView, dirtyRect: nil) { table, tableRect, lineRects, origin, equalColWidth in
            guard resolvedRect == nil, NSIntersectionRange(table.fullRange, selectedRange).length > 0 else { return }

            let headerBottomY = (lineRects.first?.maxY ?? tableRect.minY) + origin.y
            let visibleBodyRects = Array(lineRects.dropFirst(2))

            var candidates: [(row: MarkdownTableBlock.RowLayout, topY: CGFloat, height: CGFloat, font: NSFont)] = [
                (table.headerRow, tableRect.minY, max(0, headerBottomY - tableRect.minY), table.headerFont)
            ]

            for (rowIdx, bodyRow) in table.bodyRows.enumerated() where rowIdx < visibleBodyRects.count {
                let rect = visibleBodyRects[rowIdx]
                candidates.append((bodyRow, rect.minY + origin.y, rect.height, table.regularFont))
            }

            for candidate in candidates {
                for cell in candidate.row.cells where cell.columnIndex < table.columnCount {
                    let intersection = NSIntersectionRange(selectedRange, cell.contentRange)
                    guard intersection.length > 0 else { continue }

                    let nsCellText = cell.text as NSString
                    let localStart = max(0, intersection.location - cell.contentRange.location)
                    let localLength = min(intersection.length, max(0, nsCellText.length - localStart))
                    let attrs: [NSAttributedString.Key: Any] = [.font: candidate.font]

                    let prefixWidth = localStart > 0
                        ? (nsCellText.substring(to: localStart) as NSString).size(withAttributes: attrs).width
                        : 0
                    let selectionWidth = localLength > 0
                        ? (nsCellText.substring(with: NSRange(location: localStart, length: localLength)) as NSString).size(withAttributes: attrs).width
                        : 8

                    let cellInnerLeft = tableRect.minX + (CGFloat(cell.columnIndex) * equalColWidth) + cellHorizontalPadding
                    let cellInnerWidth = max(10, equalColWidth - (cellHorizontalPadding * 2))
                    let clampedX = min(cellInnerLeft + prefixWidth, cellInnerLeft + cellInnerWidth)
                    let clampedWidth = max(6, min(selectionWidth, (cellInnerLeft + cellInnerWidth) - clampedX))

                    resolvedRect = NSRect(
                        x: clampedX,
                        y: candidate.topY,
                        width: clampedWidth,
                        height: candidate.height
                    )
                    return
                }
            }
        }

        return resolvedRect
    }

    /// Indique si l'index de sélection se situe dans un tableau rendu (pour éviter le double curseur brut).
    static func isLocationInsideTable(_ location: Int, in textView: NSTextView) -> Bool {
        guard let textStorage = textView.textStorage, textStorage.length > 0 else { return false }
        let safeIndex = min(max(0, location), textStorage.length - 1)
        return textStorage.attribute(.valentineTable, at: safeIndex, effectiveRange: nil) != nil
    }

    /// Gère Tab, Shift+Tab et Entrée à l'intérieur d'un tableau Markdown.
    static func handleNavigation(_ action: TableNavigationAction, in textView: NSTextView) -> Bool {
        guard let textStorage = textView.textStorage, textStorage.length > 0 else { return false }

        let selectedRange = textView.selectedRange()
        let location = selectedRange.location
        let safeIndex = min(max(0, location), textStorage.length - 1)

        guard let table = textStorage.attribute(.valentineTable, at: safeIndex, effectiveRange: nil) as? MarkdownTableBlock else {
            return false
        }

        let isHeader: Bool
        let bodyRowIndex: Int?
        let currentRow: MarkdownTableBlock.RowLayout

        if location >= table.headerRow.lineRange.location && location < NSMaxRange(table.headerRow.lineRange) {
            isHeader = true
            bodyRowIndex = nil
            currentRow = table.headerRow
        } else if let foundIdx = table.bodyRows.firstIndex(where: {
            location >= $0.lineRange.location && location < NSMaxRange($0.lineRange)
        }) {
            isHeader = false
            bodyRowIndex = foundIdx
            currentRow = table.bodyRows[foundIdx]
        } else if !table.bodyRows.isEmpty,
                  let lastRow = table.bodyRows.last,
                  location == NSMaxRange(lastRow.lineRange),
                  !lineEndsWithNewline(lastRow.lineRange, in: textStorage.string as NSString) {
            isHeader = false
            bodyRowIndex = table.bodyRows.count - 1
            currentRow = lastRow
        } else {
            return false
        }

        let colIdx: Int = {
            for cell in currentRow.cells {
                let start = cell.leadingPipeRange?.location ?? cell.contentRange.location
                let end = cell.trailingPipeRange.map(NSMaxRange) ?? NSMaxRange(cell.contentRange)
                if location >= start && location <= end {
                    return cell.columnIndex
                }
            }
            return 0
        }()

        switch action {
        case .nextCell:
            if colIdx + 1 < currentRow.cells.count {
                moveCaret(to: NSMaxRange(currentRow.cells[colIdx + 1].contentRange), in: textView)
                return true
            }
            if isHeader {
                if let firstBody = table.bodyRows.first, let firstCell = firstBody.cells.first {
                    moveCaret(to: NSMaxRange(firstCell.contentRange), in: textView)
                } else {
                    insertBlankRow(after: table.separatorLineRange, columnCount: table.columnCount, focusColumn: 0, in: textView)
                }
                return true
            }
            if let rIdx = bodyRowIndex {
                if rIdx + 1 < table.bodyRows.count, let firstCell = table.bodyRows[rIdx + 1].cells.first {
                    moveCaret(to: NSMaxRange(firstCell.contentRange), in: textView)
                } else {
                    insertBlankRow(after: currentRow.lineRange, columnCount: table.columnCount, focusColumn: 0, in: textView)
                }
                return true
            }
            return false

        case .previousCell:
            if colIdx > 0, colIdx - 1 < currentRow.cells.count {
                moveCaret(to: NSMaxRange(currentRow.cells[colIdx - 1].contentRange), in: textView)
                return true
            }
            if let rIdx = bodyRowIndex {
                if rIdx > 0, let lastCell = table.bodyRows[rIdx - 1].cells.last {
                    moveCaret(to: NSMaxRange(lastCell.contentRange), in: textView)
                } else if let lastHeaderCell = table.headerRow.cells.last {
                    moveCaret(to: NSMaxRange(lastHeaderCell.contentRange), in: textView)
                }
                return true
            }
            if let firstHeaderCell = table.headerRow.cells.first {
                moveCaret(to: NSMaxRange(firstHeaderCell.contentRange), in: textView)
            }
            return true

        case .newRowOrExit:
            if isHeader {
                if let firstBody = table.bodyRows.first {
                    let targetCol = min(colIdx, max(0, firstBody.cells.count - 1))
                    moveCaret(to: NSMaxRange(firstBody.cells[targetCol].contentRange), in: textView)
                } else {
                    insertBlankRow(after: table.separatorLineRange, columnCount: table.columnCount, focusColumn: 0, in: textView)
                }
                return true
            }

            if let rIdx = bodyRowIndex {
                let isRowEmpty = currentRow.cells.allSatisfy { $0.text.isEmpty }
                let isLastRow = (rIdx == table.bodyRows.count - 1)

                if isRowEmpty && isLastRow {
                    exitTable(removingEmptyLastRow: currentRow.lineRange, in: textView)
                    return true
                }

                insertBlankRow(after: currentRow.lineRange, columnCount: table.columnCount, focusColumn: 0, in: textView)
                return true
            }
            return false
        }
    }

    private static func moveCaret(to location: Int, in textView: NSTextView) {
        let safeLocation = max(0, min(location, (textView.string as NSString).length))
        textView.setSelectedRange(NSRange(location: safeLocation, length: 0))
        textView.scrollRangeToVisible(NSRange(location: safeLocation, length: 0))
        textView.needsDisplay = true
    }

    private static func insertBlankRow(
        after lineRange: NSRange,
        columnCount: Int,
        focusColumn: Int,
        in textView: NSTextView
    ) {
        guard let textStorage = textView.textStorage else { return }
        let nsString = textStorage.string as NSString
        let hasNewline = lineEndsWithNewline(lineRange, in: nsString)
        let blankRow = "|" + String(repeating: "  |", count: max(2, columnCount))
        let clampedCol = max(0, min(focusColumn, columnCount - 1))
        let cellCenterOffset = 2 + (3 * clampedCol)

        let insertionLocation = NSMaxRange(lineRange)
        let replacementRange = NSRange(location: insertionLocation, length: 0)
        let insertionText = hasNewline ? "\(blankRow)\n" : "\n\(blankRow)"
        let targetCaret = insertionLocation + (hasNewline ? 0 : 1) + cellCenterOffset

        guard textView.shouldChangeText(in: replacementRange, replacementString: insertionText) else { return }
        textStorage.replaceCharacters(in: replacementRange, with: insertionText)
        textView.didChangeText()
        moveCaret(to: targetCaret, in: textView)
    }

    private static func exitTable(removingEmptyLastRow rowRange: NSRange, in textView: NSTextView) {
        guard let textStorage = textView.textStorage else { return }
        let nsString = textStorage.string as NSString
        let hasNewline = lineEndsWithNewline(rowRange, in: nsString)
        let replacement = hasNewline ? "\n" : "\n\n"
        let targetCaret = rowRange.location + 1

        guard textView.shouldChangeText(in: rowRange, replacementString: replacement) else { return }
        textStorage.replaceCharacters(in: rowRange, with: replacement)
        textView.didChangeText()
        moveCaret(to: targetCaret, in: textView)
    }

    private static func lineEndsWithNewline(_ lineRange: NSRange, in nsString: NSString) -> Bool {
        guard lineRange.length > 0, NSMaxRange(lineRange) <= nsString.length else { return false }
        let lastChar = nsString.character(at: NSMaxRange(lineRange) - 1)
        return lastChar == 10 || lastChar == 13
    }

    static func drawTables(in textView: NSTextView, dirtyRect: NSRect) {
        let selectedRange = textView.selectedRange()
        let isEditorFocused = textView.window?.firstResponder === textView
        let activeCaretLocation: Int? = (isEditorFocused && selectedRange.length == 0) ? selectedRange.location : nil
        let caretColor = textView.insertionPointColor ?? NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 1.0)

        textView.effectiveAppearance.performAsCurrentDrawingAppearance {
            let labelColor = NSColor.labelColor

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
                        headerBackgroundColor.setFill()
                        colHeaderRect.fill()
                    }

                    for (rowIdx, rect) in visibleBodyRects.enumerated() where rowIdx % 2 == 1 {
                        let cellStripeRect = NSRect(
                            x: colRect.minX,
                            y: rect.minY + origin.y,
                            width: colRect.width,
                            height: rect.height
                        )
                        alternatingRowColor.setFill()
                        cellStripeRect.fill()
                    }

                    if colIdx < table.columnCount - 1 {
                        let rightEdgeX = colRect.maxX
                        innerGridColor.setFill()
                        let vLine = NSRect(x: round(rightEdgeX), y: colRect.minY, width: 0.5, height: colRect.height)
                        vLine.fill()
                    }
                }

                // 2. Filet horizontal rouge Olivetti sous l'en-tête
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
                        font: table.headerFont,
                        textColor: labelColor,
                        selectedRange: selectedRange,
                        caretLocation: activeCaretLocation,
                        caretColor: caretColor
                    )
                }

                // 3. Texte des lignes du corps aligné à gauche dans chaque colonne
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
                        font: table.regularFont,
                        textColor: labelColor,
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

    private static func forEachTableGeometry(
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

    private static func drawRowCells(
        _ row: MarkdownTableBlock.RowLayout,
        bandTopY: CGFloat,
        bandHeight: CGFloat,
        tableStartX: CGFloat,
        equalColWidth: CGFloat,
        columnCount: Int,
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

        for cell in row.cells where cell.columnIndex < columnCount {
            let colIdx = cell.columnIndex
            let nsCellText = cell.text as NSString
            let attrString = NSAttributedString(string: cell.text, attributes: attrs)
            let textSize = cell.text.isEmpty
                ? NSSize(width: 0, height: ceil(font.ascender - font.descender))
                : attrString.size()

            let cellInnerLeft = tableStartX + (CGFloat(colIdx) * equalColWidth) + cellHorizontalPadding
            let cellInnerWidth = max(10, equalColWidth - (cellHorizontalPadding * 2))
            let drawY = bandTopY + max(0, (bandHeight - textSize.height) / 2.0)

            let cellSelection = NSIntersectionRange(selectedRange, cell.contentRange)
            let hasCellSelection = cellSelection.length > 0 && nsCellText.length > 0

            let isCaretInCell: Bool
            if let caretLocation {
                isCaretInCell = caretLocation >= cell.contentRange.location && caretLocation <= NSMaxRange(cell.contentRange)
            } else {
                isCaretInCell = false
            }

            guard !cell.text.isEmpty || isCaretInCell else { continue }

            NSGraphicsContext.saveGraphicsState()
            NSRect(x: cellInnerLeft - 2, y: bandTopY, width: cellInnerWidth + 4, height: bandHeight).clip()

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
                        x: cellInnerLeft + prefixWidth - 1.5,
                        y: drawY,
                        width: selWidth + 3,
                        height: textSize.height
                    )
                    let highlightPath = NSBezierPath(roundedRect: highlightRect, xRadius: 3, yRadius: 3)
                    NSColor.selectedTextBackgroundColor.setFill()
                    highlightPath.fill()
                }
            }

            if !cell.text.isEmpty {
                attrString.draw(at: NSPoint(x: cellInnerLeft, y: drawY))
            }

            if isCaretInCell {
                let caretX = min(cellInnerLeft + textSize.width + 1, cellInnerLeft + cellInnerWidth)
                let caretRect = NSRect(x: round(caretX), y: drawY + 1, width: 1.5, height: max(12, textSize.height - 2))
                caretColor.setFill()
                caretRect.fill()
            }

            NSGraphicsContext.restoreGraphicsState()
        }
    }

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
