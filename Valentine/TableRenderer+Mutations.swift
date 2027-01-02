import AppKit

extension TableRenderer {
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
            let isLast = cell.columnIndex == table.columnCount - 1
            if location >= start && (isLast ? location <= end : location < end) {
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

            let scrollView = textView.enclosingScrollView
            let clipView = scrollView?.contentView
            let savedOrigin = clipView?.bounds.origin

            guard textView.shouldChangeText(in: removalRange, replacementString: "") else {
                return false
            }
            textStorage.replaceCharacters(in: removalRange, with: "")
            textView.didChangeText()

            let finalCaret = min(removalRange.location, (textView.string as NSString).length)
            textView.setSelectedRange(NSRange(location: finalCaret, length: 0))

            if let scrollView, let clipView, let savedOrigin {
                let maxY = max(-clipView.contentInsets.top, textView.bounds.height - clipView.bounds.height + clipView.contentInsets.bottom)
                let clampedY = min(max(savedOrigin.y, -clipView.contentInsets.top), maxY)
                clipView.setBoundsOrigin(NSPoint(x: savedOrigin.x, y: clampedY))
                scrollView.reflectScrolledClipView(clipView)
            }
            textView.needsDisplay = true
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
            quoteDepth: table.quoteDepth,
            trailingNewline: hasTrailingNewline
        )

        let desiredLineIndex: Int = targetIsHeader ? 0 : (2 + (targetBodyRow ?? 0))
        let caretOffset = caretOffsetInSerializedTable(
            serialized,
            lineIndex: desiredLineIndex,
            columnIndex: targetCol
        )

        let scrollView = textView.enclosingScrollView
        let clipView = scrollView?.contentView
        let savedOrigin = clipView?.bounds.origin

        guard textView.shouldChangeText(in: table.fullRange, replacementString: serialized) else {
            return false
        }
        textStorage.replaceCharacters(in: table.fullRange, with: serialized)
        textView.didChangeText()

        let finalCaret = table.fullRange.location + caretOffset
        let safeCaret = max(0, min(finalCaret, (textView.string as NSString).length))
        textView.setSelectedRange(NSRange(location: safeCaret, length: 0))

        if let scrollView, let clipView, let savedOrigin {
            let maxY = max(-clipView.contentInsets.top, textView.bounds.height - clipView.bounds.height + clipView.contentInsets.bottom)
            let clampedY = min(max(savedOrigin.y, -clipView.contentInsets.top), maxY)
            clipView.setBoundsOrigin(NSPoint(x: savedOrigin.x, y: clampedY))
            scrollView.reflectScrolledClipView(clipView)
        }
        textView.needsDisplay = true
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
            rows: rows,
            quoteDepth: table.quoteDepth
        )
    }

    private static func quotePrefix(for depth: Int) -> String {
        let clamped = min(max(0, depth), 6)
        return clamped > 0 ? String(repeating: "> ", count: clamped) : ""
    }

    private static func serializeAlignedMarkdownTable(
        headers: [String],
        alignments: [MarkdownTableBlock.ColumnAlignment],
        rows: [[String]],
        quoteDepth: Int
    ) -> String {
        let prefix = quotePrefix(for: quoteDepth)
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
            return prefix + "|" + padded.joined(separator: "|") + "|"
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
        let separatorLine = prefix + "|" + separatorCells.joined(separator: "|") + "|"
        let bodyLines = rows.map(formatRow)

        return ([headerLine, separatorLine] + bodyLines).joined(separator: "\n")
    }

    private static func serializeMarkdownTable(
        headers: [String],
        alignments: [MarkdownTableBlock.ColumnAlignment],
        rows: [[String]],
        quoteDepth: Int,
        trailingNewline: Bool
    ) -> String {
        let prefix = quotePrefix(for: quoteDepth)

        func formatRow(_ cells: [String]) -> String {
            let formattedCells = cells.map { cell in
                cell.isEmpty ? "  " : " \(cell) "
            }
            return prefix + "|" + formattedCells.joined(separator: "|") + "|"
        }

        let headerLine = formatRow(headers)
        let separatorCells = alignments.map { alignment -> String in
            switch alignment {
            case .left:   return " --- "
            case .center: return " :---: "
            case .right:  return " ---: "
            }
        }
        let separatorLine = prefix + "|" + separatorCells.joined(separator: "|") + "|"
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
        let pipePositions = unescapedPipePositions(in: line, upTo: line.length)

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
}
