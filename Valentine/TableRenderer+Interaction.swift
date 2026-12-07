import AppKit

extension TableRenderer {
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
            let textWidth = cell.renderedWidth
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
                    let fullTextWidth = cell.renderedWidth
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

    static func moveCaret(to location: Int, in textView: NSTextView) {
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
}
