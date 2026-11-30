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

    /// Renvoie le contexte complet (coordonnées visuelles, indices de ligne/colonne, alignement) de la cellule active.
    static func activeCellContext(in textView: NSTextView) -> ActiveTableCellContext? {
        guard let textStorage = textView.textStorage, textStorage.length > 0 else { return nil }
        let selection = textView.selectedRange()
        let location = selection.location
        let safeIndex = min(max(0, location), textStorage.length - 1)

        guard textStorage.attribute(.valentineTable, at: safeIndex, effectiveRange: nil) != nil else {
            return nil
        }

        var resolvedContext: ActiveTableCellContext?

        forEachTableGeometry(in: textView, dirtyRect: nil) { table, tableRect, lineRects, origin, equalColWidth in
            guard resolvedContext == nil else { return }
            guard location >= table.fullRange.location && location <= NSMaxRange(table.fullRange) else { return }

            let nsString = textStorage.string as NSString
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
                      !lineEndsWithNewline(lastRow.lineRange, in: nsString) {
                isHeader = false
                bodyRowIndex = table.bodyRows.count - 1
                currentRow = lastRow
            } else {
                return
            }

            var colIdx = 0
            for cell in currentRow.cells {
                let start = cell.leadingPipeRange?.location ?? cell.contentRange.location
                let end = cell.trailingPipeRange.map(NSMaxRange) ?? NSMaxRange(cell.contentRange)
                if location >= start && location <= end {
                    colIdx = cell.columnIndex
                    break
                }
            }

            let clampedCol = min(max(0, colIdx), max(0, table.columnCount - 1))
            let headerBottomY = (lineRects.first?.maxY ?? tableRect.minY) + origin.y
            let visibleBodyRects = Array(lineRects.dropFirst(2))

            let bandTopY: CGFloat
            let bandHeight: CGFloat
            if isHeader {
                bandTopY = tableRect.minY
                bandHeight = max(0, headerBottomY - tableRect.minY)
            } else if let rIdx = bodyRowIndex, rIdx < visibleBodyRects.count {
                let rect = visibleBodyRects[rIdx]
                bandTopY = rect.minY + origin.y
                bandHeight = rect.height
            } else {
                return
            }

            let cellRect = NSRect(
                x: tableRect.minX + (CGFloat(clampedCol) * equalColWidth),
                y: bandTopY,
                width: equalColWidth,
                height: bandHeight
            )
            let alignment = clampedCol < table.alignments.count ? table.alignments[clampedCol] : .left
            let cellInsertionLocation = currentRow.cells
                .first(where: { $0.columnIndex == clampedCol })
                .map { NSMaxRange($0.contentRange) } ?? location

            resolvedContext = ActiveTableCellContext(
                tableFullRange: table.fullRange,
                isHeader: isHeader,
                bodyRowIndex: bodyRowIndex,
                columnIndex: clampedCol,
                columnCount: table.columnCount,
                alignment: alignment,
                cellRect: cellRect,
                insertionLocation: cellInsertionLocation
            )
        }

        return resolvedContext
    }

    /// Renvoie le contexte de la cellule située sous le curseur de la souris.
    static func cellContext(at point: NSPoint, in textView: NSTextView) -> ActiveTableCellContext? {
        var resolvedContext: ActiveTableCellContext?

        forEachTableGeometry(in: textView, dirtyRect: nil) { table, tableRect, lineRects, origin, equalColWidth in
            guard resolvedContext == nil, tableRect.contains(point) else { return }

            let relativeX = point.x - tableRect.minX
            let colIdx = min(max(0, Int(floor(relativeX / equalColWidth))), max(0, table.columnCount - 1))

            let headerBottomY = (lineRects.first?.maxY ?? tableRect.minY) + origin.y
            let visibleBodyRects = Array(lineRects.dropFirst(2))

            let isHeader: Bool
            let bodyRowIndex: Int?
            let targetRow: MarkdownTableBlock.RowLayout?
            let bandTopY: CGFloat
            let bandHeight: CGFloat

            if point.y < headerBottomY || visibleBodyRects.isEmpty || table.bodyRows.isEmpty {
                isHeader = true
                bodyRowIndex = nil
                targetRow = table.headerRow
                bandTopY = tableRect.minY
                bandHeight = max(0, headerBottomY - tableRect.minY)
            } else {
                isHeader = false
                var matchedIdx: Int?
                for (rowIdx, rect) in visibleBodyRects.enumerated() {
                    guard rowIdx < table.bodyRows.count else { break }
                    let rowTop = rect.minY + origin.y
                    let rowBottom = rowIdx == visibleBodyRects.count - 1 ? tableRect.maxY : (rect.maxY + origin.y)
                    if point.y >= rowTop && point.y <= rowBottom {
                        matchedIdx = rowIdx
                        break
                    }
                }
                let finalIdx = matchedIdx ?? max(0, table.bodyRows.count - 1)
                bodyRowIndex = finalIdx
                targetRow = finalIdx < table.bodyRows.count ? table.bodyRows[finalIdx] : nil
                let rect = visibleBodyRects[min(finalIdx, visibleBodyRects.count - 1)]
                bandTopY = rect.minY + origin.y
                bandHeight = rect.height
            }

            let cellRect = NSRect(
                x: tableRect.minX + (CGFloat(colIdx) * equalColWidth),
                y: bandTopY,
                width: equalColWidth,
                height: bandHeight
            )
            let alignment = colIdx < table.alignments.count ? table.alignments[colIdx] : .left
            let insertionLoc = targetRow?.cells
                .first(where: { $0.columnIndex == colIdx })
                .map { NSMaxRange($0.contentRange) } ?? table.fullRange.location

            resolvedContext = ActiveTableCellContext(
                tableFullRange: table.fullRange,
                isHeader: isHeader,
                bodyRowIndex: bodyRowIndex,
                columnIndex: colIdx,
                columnCount: table.columnCount,
                alignment: alignment,
                cellRect: cellRect,
                insertionLocation: insertionLoc
            )
        }

        return resolvedContext
    }

    /// Applique une mutation structurelle (lignes, colonnes, alignement) sur le tableau contenant le curseur.
    @discardableResult
    static func applyMutation(_ mutation: TableStructureMutation, in textView: NSTextView) -> Bool {
        guard let textStorage = textView.textStorage, textStorage.length > 0 else { return false }
        let selection = textView.selectedRange()
        let location = selection.location
        let safeIndex = min(max(0, location), textStorage.length - 1)

        guard let table = textStorage.attribute(.valentineTable, at: safeIndex, effectiveRange: nil) as? MarkdownTableBlock else {
            return false
        }

        let nsString = textStorage.string as NSString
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
                  !lineEndsWithNewline(lastRow.lineRange, in: nsString) {
            isHeader = false
            bodyRowIndex = table.bodyRows.count - 1
            currentRow = lastRow
        } else {
            return false
        }

        var colIdx = 0
        for cell in currentRow.cells {
            let start = cell.leadingPipeRange?.location ?? cell.contentRange.location
            let end = cell.trailingPipeRange.map(NSMaxRange) ?? NSMaxRange(cell.contentRange)
            if location >= start && location <= end {
                colIdx = cell.columnIndex
                break
            }
        }
        colIdx = min(max(0, colIdx), max(0, table.columnCount - 1))

        var headers: [String] = (0..<table.columnCount).map { idx in
            table.headerRow.cells.first(where: { $0.columnIndex == idx })?.text ?? ""
        }
        var alignments = table.alignments
        while alignments.count < table.columnCount {
            alignments.append(.left)
        }
        var rows: [[String]] = table.bodyRows.map { row in
            (0..<table.columnCount).map { idx in
                row.cells.first(where: { $0.columnIndex == idx })?.text ?? ""
            }
        }

        var targetBodyRow: Int? = bodyRowIndex
                var targetIsHeader = isHeader
                var targetCol = colIdx

                switch mutation {
                case .deleteTable:
                    var removalRange = table.fullRange
                    let afterTable = NSMaxRange(removalRange)
                    if afterTable < nsString.length, nsString.character(at: afterTable) == 10 {
                        removalRange.length += 1
                    }

                    guard textView.shouldChangeText(in: removalRange, replacementString: "") else {
                        return false
                    }
                    textStorage.replaceCharacters(in: removalRange, with: "")
                    textView.didChangeText()

                    let finalCaret = min(removalRange.location, (textView.string as NSString).length)
                    moveCaret(to: finalCaret, in: textView)
                    return true

                case .insertRowAbove:
                            let emptyRow = Array(repeating: "", count: table.columnCount)
                            if isHeader {
                                rows.insert(headers, at: 0)
                                headers = emptyRow
                                targetIsHeader = true
                                targetBodyRow = nil
                            } else if let rIdx = bodyRowIndex {
                                rows.insert(emptyRow, at: rIdx)
                                targetIsHeader = false
                                targetBodyRow = rIdx
                            }

        case .insertRowBelow:
            let emptyRow = Array(repeating: "", count: table.columnCount)
            if isHeader {
                rows.insert(emptyRow, at: 0)
                targetIsHeader = false
                targetBodyRow = 0
            } else if let rIdx = bodyRowIndex {
                let insertIdx = min(rIdx + 1, rows.count)
                rows.insert(emptyRow, at: insertIdx)
                targetIsHeader = false
                targetBodyRow = insertIdx
            }

        case .deleteRow:
            guard !isHeader, let rIdx = bodyRowIndex, rIdx < rows.count else { return false }
            rows.remove(at: rIdx)
            if rows.isEmpty {
                targetIsHeader = true
                targetBodyRow = nil
            } else {
                targetIsHeader = false
                targetBodyRow = min(rIdx, rows.count - 1)
            }

        case .insertColumnLeft:
            let insertCol = colIdx
            headers.insert("", at: insertCol)
            alignments.insert(.left, at: insertCol)
            for idx in rows.indices {
                rows[idx].insert("", at: insertCol)
            }
            targetCol = insertCol

        case .insertColumnRight:
            let insertCol = min(colIdx + 1, headers.count)
            headers.insert("", at: insertCol)
            alignments.insert(.left, at: insertCol)
            for idx in rows.indices {
                rows[idx].insert("", at: insertCol)
            }
            targetCol = insertCol

        case .deleteColumn:
            guard headers.count > 2, colIdx < headers.count else { return false }
            headers.remove(at: colIdx)
            alignments.remove(at: colIdx)
            for idx in rows.indices where colIdx < rows[idx].count {
                rows[idx].remove(at: colIdx)
            }
            targetCol = min(colIdx, headers.count - 1)

        case .setColumnAlignment(let newAlignment):
            guard colIdx < alignments.count else { return false }
            alignments[colIdx] = newAlignment
        }

        let hasTrailingNewline = lineEndsWithNewline(table.fullRange, in: nsString)
        let serialized = serializeMarkdownTable(
            headers: headers,
            alignments: alignments,
            rows: rows,
            trailingNewline: hasTrailingNewline
        )

        let desiredLineIndex: Int = targetIsHeader ? 0 : (2 + (targetBodyRow ?? 0))
        let caretOffset = caretOffsetInSerializedTable(
            serialized,
            lineIndex: desiredLineIndex,
            columnIndex: targetCol
        )

        guard textView.shouldChangeText(in: table.fullRange, replacementString: serialized) else {
            return false
        }
        textStorage.replaceCharacters(in: table.fullRange, with: serialized)
        textView.didChangeText()

        let finalCaret = table.fullRange.location + caretOffset
        moveCaret(to: finalCaret, in: textView)
        return true
    }
    
    /// Extrait et formate proprement en Markdown aligné le tableau contenant l'index `location`.
        static func markdownString(forTableAt location: Int, in textView: NSTextView) -> String? {
            guard let textStorage = textView.textStorage, textStorage.length > 0 else { return nil }
            let safeIndex = min(max(0, location), textStorage.length - 1)

            guard let table = textStorage.attribute(.valentineTable, at: safeIndex, effectiveRange: nil) as? MarkdownTableBlock else {
                return nil
            }

            let headers: [String] = (0..<table.columnCount).map { idx in
                table.headerRow.cells.first(where: { $0.columnIndex == idx })?.text ?? ""
            }
            var alignments = table.alignments
            while alignments.count < table.columnCount {
                alignments.append(.left)
            }
            let rows: [[String]] = table.bodyRows.map { row in
                (0..<table.columnCount).map { idx in
                    row.cells.first(where: { $0.columnIndex == idx })?.text ?? ""
                }
            }

            return serializeAlignedMarkdownTable(
                headers: headers,
                alignments: alignments,
                rows: rows
            )
        }

        private static func serializeAlignedMarkdownTable(
            headers: [String],
            alignments: [MarkdownTableBlock.ColumnAlignment],
            rows: [[String]]
        ) -> String {
            let colCount = headers.count
            var colWidths = Array(repeating: 3, count: colCount)

            for col in 0..<colCount {
                colWidths[col] = max(colWidths[col], headers[col].count)
                for row in rows where col < row.count {
                    colWidths[col] = max(colWidths[col], row[col].count)
                }
            }

            func padCell(_ text: String, width: Int, alignment: MarkdownTableBlock.ColumnAlignment) -> String {
                let missing = max(0, width - text.count)
                switch alignment {
                case .left:
                    return text + String(repeating: " ", count: missing)
                case .right:
                    return String(repeating: " ", count: missing) + text
                case .center:
                    let leftPad = missing / 2
                    let rightPad = missing - leftPad
                    return String(repeating: " ", count: leftPad) + text + String(repeating: " ", count: rightPad)
                }
            }

            func formatRow(_ cells: [String]) -> String {
                let padded = (0..<colCount).map { col in
                    let raw = col < cells.count ? cells[col] : ""
                    let align = col < alignments.count ? alignments[col] : .left
                    return " " + padCell(raw, width: colWidths[col], alignment: align) + " "
                }
                return "|" + padded.joined(separator: "|") + "|"
            }

            let headerLine = formatRow(headers)
            let separatorCells = (0..<colCount).map { col -> String in
                let width = colWidths[col]
                let align = col < alignments.count ? alignments[col] : .left
                switch align {
                case .left:
                    return " " + String(repeating: "-", count: width) + " "
                case .center:
                    let dashes = max(1, width - 2)
                    return " :" + String(repeating: "-", count: dashes) + ": "
                case .right:
                    let dashes = max(2, width - 1)
                    return " " + String(repeating: "-", count: dashes) + ": "
                }
            }
            let separatorLine = "|" + separatorCells.joined(separator: "|") + "|"
            let bodyLines = rows.map(formatRow)

            return ([headerLine, separatorLine] + bodyLines).joined(separator: "\n")
        }

    private static func serializeMarkdownTable(
        headers: [String],
        alignments: [MarkdownTableBlock.ColumnAlignment],
        rows: [[String]],
        trailingNewline: Bool
    ) -> String {
        func formatRow(_ cells: [String]) -> String {
            let formattedCells = cells.map { cell in
                cell.isEmpty ? "  " : " \(cell) "
            }
            return "|" + formattedCells.joined(separator: "|") + "|"
        }

        let headerLine = formatRow(headers)
        let separatorCells = alignments.map { alignment -> String in
            switch alignment {
            case .left:   return " --- "
            case .center: return " :---: "
            case .right:  return " ---: "
            }
        }
        let separatorLine = "|" + separatorCells.joined(separator: "|") + "|"
        let bodyLines = rows.map(formatRow)

        let allLines = [headerLine, separatorLine] + bodyLines
        var joined = allLines.joined(separator: "\n")
        if trailingNewline {
            joined += "\n"
        }
        return joined
    }

    private static func caretOffsetInSerializedTable(
        _ serialized: String,
        lineIndex: Int,
        columnIndex: Int
    ) -> Int {
        let lines = serialized.components(separatedBy: "\n")
        var lineStartOffset = 0
        for idx in 0..<min(lineIndex, lines.count) {
            lineStartOffset += (lines[idx] as NSString).length + 1
        }
        guard lineIndex < lines.count else { return lineStartOffset }

        let line = lines[lineIndex] as NSString
        var pipePositions: [Int] = []
        for idx in 0..<line.length where line.character(at: idx) == 124 {
            pipePositions.append(idx)
        }

        let clampedCol = min(max(0, columnIndex), max(0, pipePositions.count - 2))
        guard clampedCol + 1 < pipePositions.count else { return lineStartOffset }

        let leftPipe = pipePositions[clampedCol]
        let rightPipe = pipePositions[clampedCol + 1]
        var contentEnd = rightPipe
        while contentEnd > leftPipe + 1 && line.character(at: contentEnd - 1) == 32 {
            contentEnd -= 1
        }
        let caretInLine = max(leftPipe + 2, contentEnd)
        return lineStartOffset + min(caretInLine, max(0, rightPipe - 1))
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
                    let rowTop = rect.minY + origin.y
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
                    let rowTop = rect.minY + origin.y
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
            let alignment = colIdx < table.alignments.count ? table.alignments[colIdx] : .left
            let textWidth = (nsCellText as NSString).size(withAttributes: attrs).width
            let cellInnerLeft = alignedTextStartX(
                tableStartX: tableRect.minX,
                colIdx: colIdx,
                equalColWidth: equalColWidth,
                textWidth: textWidth,
                alignment: alignment,
                reserveTrailingHandle: false
            )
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
                    let fullTextWidth = (nsCellText as NSString).size(withAttributes: attrs).width
                    let alignment = cell.columnIndex < table.alignments.count ? table.alignments[cell.columnIndex] : .left

                    let prefixWidth = localStart > 0
                        ? (nsCellText.substring(to: localStart) as NSString).size(withAttributes: attrs).width
                        : 0
                    let selectionWidth = localLength > 0
                        ? (nsCellText.substring(with: NSRange(location: localStart, length: localLength)) as NSString).size(withAttributes: attrs).width
                        : 8

                    let cellInnerLeft = alignedTextStartX(
                        tableStartX: tableRect.minX,
                        colIdx: cell.columnIndex,
                        equalColWidth: equalColWidth,
                        textWidth: fullTextWidth,
                        alignment: alignment,
                        reserveTrailingHandle: false
                    )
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

    private static func alignedTextStartX(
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

        for cell in row.cells where cell.columnIndex < columnCount {
            let colIdx = cell.columnIndex
            let nsCellText = cell.text as NSString
            let attrString = NSAttributedString(string: cell.text, attributes: attrs)
            let textSize = cell.text.isEmpty
                ? NSSize(width: 0, height: ceil(font.ascender - font.descender))
                : attrString.size()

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
                textWidth: textSize.width,
                alignment: alignment,
                reserveTrailingHandle: isCellActive
            )
            let drawY = bandTopY + max(0, (bandHeight - textSize.height) / 2.0)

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
                        height: textSize.height
                    )
                    let highlightPath = NSBezierPath(roundedRect: highlightRect, xRadius: 3, yRadius: 3)
                    NSColor.selectedTextBackgroundColor.setFill()
                    highlightPath.fill()
                }
            }

            if !cell.text.isEmpty {
                attrString.draw(at: NSPoint(x: textDrawX, y: drawY))
            }

            if isCaretInCell {
                let caretX = min(textDrawX + textSize.width + 1, cellClipLeft + cellClipWidth)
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
