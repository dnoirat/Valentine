import AppKit

extension TableRenderer {
    // MARK: - Helpers privés de géométrie & recherche

    private struct ResolvedRow {
        let isHeader: Bool
        let bodyRowIndex: Int?
        let row: MarkdownTableBlock.RowLayout
    }

    private struct HitCell {
        let columnIndex: Int
        let isHeader: Bool
        let bodyRowIndex: Int?
        let row: MarkdownTableBlock.RowLayout?
        let bandTopY: CGFloat
        let bandHeight: CGFloat
    }

    private static func rowContaining(
        location: Int,
        in table: MarkdownTableBlock,
        nsString: NSString
    ) -> ResolvedRow? {
        if location >= table.headerRow.lineRange.location && location < NSMaxRange(table.headerRow.lineRange) {
            return ResolvedRow(isHeader: true, bodyRowIndex: nil, row: table.headerRow)
        }
        if let foundIdx = table.bodyRows.firstIndex(where: {
            location >= $0.lineRange.location && location < NSMaxRange($0.lineRange)
        }) {
            return ResolvedRow(isHeader: false, bodyRowIndex: foundIdx, row: table.bodyRows[foundIdx])
        }
        if !table.bodyRows.isEmpty,
           let lastRow = table.bodyRows.last,
           location == NSMaxRange(lastRow.lineRange),
           !lineEndsWithNewline(lastRow.lineRange, in: nsString) {
            return ResolvedRow(isHeader: false, bodyRowIndex: table.bodyRows.count - 1, row: lastRow)
        }
        return nil
    }

    private static func rowAndColumn(
        at point: NSPoint,
        in table: MarkdownTableBlock,
        tableRect: NSRect,
        lineRects: [NSRect],
        origin: NSPoint,
        equalColWidth: CGFloat
    ) -> HitCell {
        let relativeX = point.x - tableRect.minX
        let colIdx = min(max(0, Int(floor(relativeX / equalColWidth))), max(0, table.columnCount - 1))

        let headerBottomY = (lineRects.first?.maxY ?? tableRect.minY) + origin.y
        let bodyRectCount = max(0, lineRects.count - 2)

        if point.y < headerBottomY || bodyRectCount == 0 || table.bodyRows.isEmpty {
            return HitCell(
                columnIndex: colIdx,
                isHeader: true,
                bodyRowIndex: nil,
                row: table.headerRow,
                bandTopY: tableRect.minY,
                bandHeight: max(0, headerBottomY - tableRect.minY)
            )
        }

        var matchedIdx: Int?
        let maxBodyRows = min(bodyRectCount, table.bodyRows.count)
        for rowIdx in 0..<maxBodyRows {
            let rect = lineRects[rowIdx + 2]
            let rowTop = rect.minY + origin.y
            let rowBottom = (rowIdx == bodyRectCount - 1) ? tableRect.maxY : (rect.maxY + origin.y)
            if point.y >= rowTop && point.y <= rowBottom {
                matchedIdx = rowIdx
                break
            }
        }

        let finalIdx = matchedIdx ?? max(0, table.bodyRows.count - 1)
        let targetRow = finalIdx < table.bodyRows.count ? table.bodyRows[finalIdx] : nil
        let rect = lineRects[min(finalIdx, bodyRectCount - 1) + 2]
        return HitCell(
            columnIndex: colIdx,
            isHeader: false,
            bodyRowIndex: finalIdx,
            row: targetRow,
            bandTopY: rect.minY + origin.y,
            bandHeight: rect.height
        )
    }

    private static func nearestCharacterOffset(
        forClickOffsetX clickOffsetX: CGFloat,
        in nsCellText: NSString,
        attributes: [NSAttributedString.Key: Any],
        fullWidth: CGFloat
    ) -> Int {
        if clickOffsetX <= 0 { return 0 }
        if clickOffsetX >= fullWidth { return nsCellText.length }

        var low = 0
        var high = nsCellText.length
        while low < high {
            let mid = (low + high) / 2
            let w = (nsCellText.substring(to: mid) as NSString).size(withAttributes: attributes).width
            if w < clickOffsetX {
                low = mid + 1
            } else {
                high = mid
            }
        }

        if low > 0 {
            let wPrev = (nsCellText.substring(to: low - 1) as NSString).size(withAttributes: attributes).width
            let wCurr = (nsCellText.substring(to: low) as NSString).size(withAttributes: attributes).width
            if abs(clickOffsetX - wPrev) <= abs(wCurr - clickOffsetX) {
                return low - 1
            }
        }
        return low
    }

    // MARK: - API publique

    /// Renvoie le contexte complet (coordonnées visuelles, indices de ligne/colonne, alignement) de la cellule active.
    static func activeCellContext(in textView: NSTextView) -> ActiveTableCellContext? {
        guard let textStorage = textView.textStorage, textStorage.length > 0 else { return nil }
        let selection = textView.selectedRange()
        let location = selection.location
        let safeIndex = min(max(0, location), textStorage.length - 1)

        guard textStorage.attribute(.valentineTable, at: safeIndex, effectiveRange: nil) != nil else {
            return nil
        }

        let nsString = textStorage.string as NSString
        var resolvedContext: ActiveTableCellContext?

        forEachTableGeometry(in: textView, dirtyRect: nil) { table, tableRect, lineRects, origin, equalColWidth in
            guard resolvedContext == nil else { return }
            guard location >= table.fullRange.location && location <= NSMaxRange(table.fullRange) else { return }

            guard let resolved = rowContaining(location: location, in: table, nsString: nsString) else {
                return
            }

            var colIdx = 0
                        for cell in resolved.row.cells {
                            let start = cell.leadingPipeRange?.location ?? cell.contentRange.location
                            let end = cell.trailingPipeRange.map(NSMaxRange) ?? NSMaxRange(cell.contentRange)
                            let isLast = cell.columnIndex == table.columnCount - 1
                            if location >= start && (isLast ? location <= end : location < end) {
                                colIdx = cell.columnIndex
                                break
                            }
                        }

            let clampedCol = min(max(0, colIdx), max(0, table.columnCount - 1))
            let headerBottomY = (lineRects.first?.maxY ?? tableRect.minY) + origin.y
            let bodyRectCount = max(0, lineRects.count - 2)

            let bandTopY: CGFloat
            let bandHeight: CGFloat
            if resolved.isHeader {
                bandTopY = tableRect.minY
                bandHeight = max(0, headerBottomY - tableRect.minY)
            } else if let rIdx = resolved.bodyRowIndex, rIdx < bodyRectCount {
                let rect = lineRects[rIdx + 2]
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
            let cellInsertionLocation = resolved.row.cells
                .first(where: { $0.columnIndex == clampedCol })
                .map { NSMaxRange($0.contentRange) } ?? location

            resolvedContext = ActiveTableCellContext(
                tableFullRange: table.fullRange,
                isHeader: resolved.isHeader,
                bodyRowIndex: resolved.bodyRowIndex,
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

            let hit = rowAndColumn(
                at: point,
                in: table,
                tableRect: tableRect,
                lineRects: lineRects,
                origin: origin,
                equalColWidth: equalColWidth
            )

            let cellRect = NSRect(
                x: tableRect.minX + (CGFloat(hit.columnIndex) * equalColWidth),
                y: hit.bandTopY,
                width: equalColWidth,
                height: hit.bandHeight
            )
            let alignment = hit.columnIndex < table.alignments.count ? table.alignments[hit.columnIndex] : .left
            let insertionLoc = hit.row?.cells
                .first(where: { $0.columnIndex == hit.columnIndex })
                .map { NSMaxRange($0.contentRange) } ?? table.fullRange.location

            resolvedContext = ActiveTableCellContext(
                tableFullRange: table.fullRange,
                isHeader: hit.isHeader,
                bodyRowIndex: hit.bodyRowIndex,
                columnIndex: hit.columnIndex,
                columnCount: table.columnCount,
                alignment: alignment,
                cellRect: cellRect,
                insertionLocation: insertionLoc
            )
        }

        return resolvedContext
    }

    /// Renvoie l'URL d'un lien Markdown situé sous `point` dans une cellule de tableau, le cas échéant.
    static func linkURL(at point: NSPoint, in textView: NSTextView) -> URL? {
        var resolvedURL: URL?

        forEachTableGeometry(in: textView, dirtyRect: nil) { table, tableRect, lineRects, origin, equalColWidth in
            guard resolvedURL == nil, tableRect.contains(point) else { return }

            let hit = rowAndColumn(
                at: point,
                in: table,
                tableRect: tableRect,
                lineRects: lineRects,
                origin: origin,
                equalColWidth: equalColWidth
            )

            guard let cell = hit.row?.cells.first(where: { $0.columnIndex == hit.columnIndex }),
                  cell.renderedAttributedText.length > 0 else { return }

            let alignment = hit.columnIndex < table.alignments.count ? table.alignments[hit.columnIndex] : .left
            let cellInnerLeft = alignedTextStartX(
                tableStartX: tableRect.minX,
                colIdx: hit.columnIndex,
                equalColWidth: equalColWidth,
                textWidth: cell.renderedWidth,
                alignment: alignment,
                reserveTrailingHandle: false
            )

            let clickOffsetX = point.x - cellInnerLeft
            guard clickOffsetX >= 0 && clickOffsetX <= cell.renderedWidth else { return }

            let attrStr = cell.renderedAttributedText
            var clickedCharIdx: Int?
            for idx in 0..<attrStr.length {
                let prefixWidth = attrStr.attributedSubstring(from: NSRange(location: 0, length: idx + 1)).size().width
                if prefixWidth >= clickOffsetX {
                    clickedCharIdx = idx
                    break
                }
            }

            if let charIdx = clickedCharIdx,
               let linkAttr = attrStr.attribute(.link, at: charIdx, effectiveRange: nil) {
                if let url = linkAttr as? URL {
                    resolvedURL = url
                } else if let str = linkAttr as? String {
                    resolvedURL = URL(string: str)
                }
            }
        }

        return resolvedURL
    }

    static func insertionLocation(forClickAt point: NSPoint, in textView: NSTextView) -> Int? {
        var resolvedLocation: Int?
        let currentSelection = textView.selectedRange()

        forEachTableGeometry(in: textView, dirtyRect: nil) { table, tableRect, lineRects, origin, equalColWidth in
            guard resolvedLocation == nil, tableRect.contains(point) else { return }

            let hit = rowAndColumn(
                at: point,
                in: table,
                tableRect: tableRect,
                lineRects: lineRects,
                origin: origin,
                equalColWidth: equalColWidth
            )

            guard let cell = hit.row?.cells.first(where: { $0.columnIndex == hit.columnIndex }) else { return }

            if hit.isHeader {
                resolvedLocation = wrappedCharacterOffset(
                    at: point,
                    in: cell,
                    table: table,
                    tableRect: tableRect,
                    headerBandHeight: hit.bandHeight,
                    equalColWidth: equalColWidth
                )
                return
            }

            let nsCellText = cell.text as NSString
            guard nsCellText.length > 0 else {
                resolvedLocation = cell.contentRange.location
                return
            }

            let rawAttrs: [NSAttributedString.Key: Any] = [.font: table.regularFont]
            let fullRawWidth = nsCellText.size(withAttributes: rawAttrs).width
            let alignment = hit.columnIndex < table.alignments.count ? table.alignments[hit.columnIndex] : .left

            let wasAlreadyActive = currentSelection.location >= cell.contentRange.location
                && currentSelection.location <= NSMaxRange(cell.contentRange)

            let trailingPad = max(cellHorizontalPadding, activeCellTrailingReserve)
            let cellClipLeft = tableRect.minX + (CGFloat(hit.columnIndex) * equalColWidth) + cellHorizontalPadding
            let cellClipWidth = max(10, equalColWidth - cellHorizontalPadding - trailingPad)

            let scrollX: CGFloat
            if wasAlreadyActive && fullRawWidth > cellClipWidth {
                let prevRawOffset = max(0, min(currentSelection.location - cell.contentRange.location, nsCellText.length))
                let prevCaretX = prevRawOffset > 0
                    ? (nsCellText.substring(to: prevRawOffset) as NSString).size(withAttributes: rawAttrs).width
                    : 0
                scrollX = cellHorizontalScrollOffset(
                    caretOffsetX: prevCaretX,
                    contentWidth: fullRawWidth,
                    cellClipWidth: cellClipWidth
                )
            } else {
                scrollX = 0
            }

            let baseDrawX = (fullRawWidth <= cellClipWidth)
                ? alignedTextStartX(
                    tableStartX: tableRect.minX,
                    colIdx: hit.columnIndex,
                    equalColWidth: equalColWidth,
                    textWidth: fullRawWidth,
                    alignment: alignment,
                    reserveTrailingHandle: true
                )
                : (cellClipLeft - scrollX)

            let localOffset = nearestCharacterOffset(
                forClickOffsetX: point.x - baseDrawX,
                in: nsCellText,
                attributes: rawAttrs,
                fullWidth: fullRawWidth
            )
            resolvedLocation = cell.contentRange.location + localOffset
        }

        return resolvedLocation
    }

    /// Déplace le curseur d'un caractère à gauche ou à droite à l'intérieur de la cellule active uniquement.
    static func handleHorizontalArrow(direction: Int, extendSelection: Bool, in textView: NSTextView) -> Bool {
        guard let textStorage = textView.textStorage, textStorage.length > 0 else { return false }
        let selectedRange = textView.selectedRange()
        let anchorLocation = direction < 0 ? selectedRange.location : NSMaxRange(selectedRange)
        let safeIndex = min(max(0, anchorLocation), textStorage.length - 1)

        guard textStorage.attribute(.valentineTable, at: safeIndex, effectiveRange: nil) != nil else {
            return false
        }

        guard let cellRange = activeCellContentRange(in: textView) else {
            return true
        }

        let cellStart = cellRange.location
        let cellEnd = NSMaxRange(cellRange)
        let nsString = textStorage.string as NSString

        if !extendSelection && selectedRange.length > 0 {
            let edge = direction < 0
                ? max(cellStart, min(selectedRange.location, cellEnd))
                : max(cellStart, min(NSMaxRange(selectedRange), cellEnd))
            textView.setSelectedRange(NSRange(location: edge, length: 0))
            textView.needsDisplay = true
            return true
        }

        let newLocation: Int
        if direction < 0 {
            guard selectedRange.location > cellStart else { return true }
            let prevRange = nsString.rangeOfComposedCharacterSequence(at: selectedRange.location - 1)
            newLocation = max(cellStart, prevRange.location)
        } else {
            let currentEnd = NSMaxRange(selectedRange)
            guard currentEnd < cellEnd else { return true }
            let nextRange = nsString.rangeOfComposedCharacterSequence(at: currentEnd)
            newLocation = min(cellEnd, NSMaxRange(nextRange))
        }

        if extendSelection {
            let start = max(cellStart, min(selectedRange.location, newLocation))
            let end = min(cellEnd, max(NSMaxRange(selectedRange), newLocation))
            textView.setSelectedRange(NSRange(location: start, length: max(0, end - start)))
        } else {
            textView.setSelectedRange(NSRange(location: newLocation, length: 0))
        }

        textView.needsDisplay = true
        return true
    }

    /// Confine ⌘← / ⌘→ (début/fin de cellule), ⌥← / ⌥→ (mot précédent/suivant), ↑ / ↓ et ⌘A (selectAll) à la cellule active.
    static func handleCellNavigationKey(_ selector: Selector, in textView: NSTextView) -> Bool {
        guard let textStorage = textView.textStorage, textStorage.length > 0,
              let cellRange = activeCellContentRange(in: textView) else {
            return false
        }

        let sel = textView.selectedRange()
        let cellStart = cellRange.location
        let cellEnd = NSMaxRange(cellRange)
        let nsString = textStorage.string as NSString

        switch selector {
        case #selector(NSText.selectAll(_:)):
            textView.setSelectedRange(cellRange)
            textView.needsDisplay = true
            return true

        case #selector(NSResponder.moveToBeginningOfLine(_:)),
             #selector(NSResponder.moveToLeftEndOfLine(_:)),
             #selector(NSResponder.moveToBeginningOfParagraph(_:)),
             #selector(NSResponder.moveUp(_:)):
            textView.setSelectedRange(NSRange(location: cellStart, length: 0))
            textView.needsDisplay = true
            return true

        case #selector(NSResponder.moveToEndOfLine(_:)),
             #selector(NSResponder.moveToRightEndOfLine(_:)),
             #selector(NSResponder.moveToEndOfParagraph(_:)),
             #selector(NSResponder.moveDown(_:)):
            textView.setSelectedRange(NSRange(location: cellEnd, length: 0))
            textView.needsDisplay = true
            return true

        case #selector(NSResponder.moveToBeginningOfLineAndModifySelection(_:)),
             #selector(NSResponder.moveToLeftEndOfLineAndModifySelection(_:)),
             #selector(NSResponder.moveToBeginningOfParagraphAndModifySelection(_:)),
             #selector(NSResponder.moveUpAndModifySelection(_:)):
            let end = min(cellEnd, NSMaxRange(sel))
            textView.setSelectedRange(NSRange(location: cellStart, length: max(0, end - cellStart)))
            textView.needsDisplay = true
            return true

        case #selector(NSResponder.moveToEndOfLineAndModifySelection(_:)),
             #selector(NSResponder.moveToRightEndOfLineAndModifySelection(_:)),
             #selector(NSResponder.moveToEndOfParagraphAndModifySelection(_:)),
             #selector(NSResponder.moveDownAndModifySelection(_:)):
            let start = max(cellStart, sel.location)
            textView.setSelectedRange(NSRange(location: start, length: max(0, cellEnd - start)))
            textView.needsDisplay = true
            return true

        case #selector(NSResponder.moveWordLeft(_:)),
             #selector(NSResponder.moveWordBackward(_:)):
            let target = previousWordBoundary(from: sel.location, minLocation: cellStart, in: nsString)
            textView.setSelectedRange(NSRange(location: target, length: 0))
            textView.needsDisplay = true
            return true

        case #selector(NSResponder.moveWordRight(_:)),
             #selector(NSResponder.moveWordForward(_:)):
            let target = nextWordBoundary(from: NSMaxRange(sel), maxLocation: cellEnd, in: nsString)
            textView.setSelectedRange(NSRange(location: target, length: 0))
            textView.needsDisplay = true
            return true

        case #selector(NSResponder.moveWordLeftAndModifySelection(_:)),
             #selector(NSResponder.moveWordBackwardAndModifySelection(_:)):
            let target = previousWordBoundary(from: sel.location, minLocation: cellStart, in: nsString)
            let end = min(cellEnd, NSMaxRange(sel))
            textView.setSelectedRange(NSRange(location: target, length: max(0, end - target)))
            textView.needsDisplay = true
            return true

        case #selector(NSResponder.moveWordRightAndModifySelection(_:)),
             #selector(NSResponder.moveWordForwardAndModifySelection(_:)):
            let target = nextWordBoundary(from: NSMaxRange(sel), maxLocation: cellEnd, in: nsString)
            let start = max(cellStart, sel.location)
            textView.setSelectedRange(NSRange(location: start, length: max(0, target - start)))
            textView.needsDisplay = true
            return true

        default:
            return false
        }
    }

    /// Calcule la plage sélectionnée lors d'un cliquer-glisser à la souris avec auto-scroll horizontal dans les cellules longues.
    static func selectionRange(
        forMouseDragFrom anchorLocation: Int,
        currentFocusLocation: Int?,
        to currentPoint: NSPoint,
        in textView: NSTextView
    ) -> (range: NSRange, focusLocation: Int)? {
        guard let textStorage = textView.textStorage, textStorage.length > 0 else { return nil }
        let safeAnchor = min(max(0, anchorLocation), textStorage.length - 1)
        guard let table = textStorage.attribute(.valentineTable, at: safeAnchor, effectiveRange: nil) as? MarkdownTableBlock else {
            return nil
        }

        let nsString = textStorage.string as NSString
        guard let targetCellInfo = cellSpanContaining(location: anchorLocation, in: table, nsString: nsString) else {
            return nil
        }

        let cellStart = targetCellInfo.cell.contentRange.location
        let cellEnd = NSMaxRange(targetCellInfo.cell.contentRange)
        let clampedAnchor = min(max(cellStart, anchorLocation), cellEnd)
        let previousFocus = currentFocusLocation.map { min(max(cellStart, $0), cellEnd) } ?? clampedAnchor

        var resolvedDragLocation = previousFocus
        forEachTableGeometry(in: textView, dirtyRect: nil) { candidateTable, tableRect, lineRects, origin, equalColWidth in
            guard candidateTable.fullRange == table.fullRange else { return }

            if targetCellInfo.isHeader {
                let headerBottomY = (lineRects.first?.maxY ?? tableRect.minY) + origin.y
                resolvedDragLocation = wrappedCharacterOffset(
                    at: currentPoint,
                    in: targetCellInfo.cell,
                    table: candidateTable,
                    tableRect: tableRect,
                    headerBandHeight: max(0, headerBottomY - tableRect.minY),
                    equalColWidth: equalColWidth
                )
            } else {
                resolvedDragLocation = characterOffset(
                    forPointX: currentPoint.x,
                    in: targetCellInfo.cell,
                    table: candidateTable,
                    tableRect: tableRect,
                    equalColWidth: equalColWidth,
                    currentFocusLocation: previousFocus
                )
            }
        }

        activeDragFocusLocation = resolvedDragLocation
        let start = min(clampedAnchor, resolvedDragLocation)
        let end = max(clampedAnchor, resolvedDragLocation)
        return (NSRange(location: start, length: end - start), resolvedDragLocation)
    }

    /// Renvoie la plage `contentRange` exacte de la cellule contenant le curseur actif.
    static func activeCellContentRange(in textView: NSTextView) -> NSRange? {
        guard let textStorage = textView.textStorage, textStorage.length > 0 else { return nil }
        let location = textView.selectedRange().location
        let safeIndex = min(max(0, location), textStorage.length - 1)
        guard let table = textStorage.attribute(.valentineTable, at: safeIndex, effectiveRange: nil) as? MarkdownTableBlock else {
            return nil
        }
        return cellSpanContaining(location: location, in: table, nsString: textStorage.string as NSString)?.cell.contentRange
    }

    private static func cellSpanContaining(
            location: Int,
            in table: MarkdownTableBlock,
            nsString: NSString
        ) -> (cell: MarkdownTableBlock.CellSpan, isHeader: Bool)? {
            guard let resolved = rowContaining(location: location, in: table, nsString: nsString) else {
                return nil
            }

            for cell in resolved.row.cells {
                let start = cell.leadingPipeRange?.location ?? cell.contentRange.location
                let end = cell.trailingPipeRange.map(NSMaxRange) ?? NSMaxRange(cell.contentRange)
                let isLast = cell.columnIndex == table.columnCount - 1
                if location >= start && (isLast ? location <= end : location < end) {
                    return (cell, resolved.isHeader)
                }
            }
            return resolved.row.cells.first.map { ($0, resolved.isHeader) }
        }

    private static func wrappedCharacterOffset(
        at point: NSPoint,
        in cell: MarkdownTableBlock.CellSpan,
        table: MarkdownTableBlock,
        tableRect: NSRect,
        headerBandHeight: CGFloat,
        equalColWidth: CGFloat
    ) -> Int {
        let nsCellText = cell.text as NSString
        guard nsCellText.length > 0 else { return cell.contentRange.location }

        let colIdx = cell.columnIndex
        let alignment = colIdx < table.alignments.count ? table.alignments[colIdx] : .left
        let nsAlignment: NSTextAlignment = {
            switch alignment {
            case .left: return .left
            case .center: return .center
            case .right: return .right
            }
        }()

        let trailingPad = max(cellHorizontalPadding, activeCellTrailingReserve)
        let cellClipLeft = tableRect.minX + (CGFloat(colIdx) * equalColWidth) + cellHorizontalPadding
        let cellClipWidth = max(10, equalColWidth - cellHorizontalPadding - trailingPad)

        let paraStyle = NSMutableParagraphStyle()
        paraStyle.alignment = nsAlignment
        paraStyle.lineBreakMode = .byWordWrapping

        let attr = NSAttributedString(
            string: cell.text,
            attributes: [
                .font: table.headerFont,
                .paragraphStyle: paraStyle
            ]
        )

        let lineHeight = ceil(table.headerFont.ascender - table.headerFont.descender)
        let textBounds = attr.boundingRect(
            with: NSSize(width: cellClipWidth, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        let textHeight = max(lineHeight, ceil(textBounds.height))
        let drawY = tableRect.minY + max(0, (headerBandHeight - textHeight) / 2.0)

        let localPoint = NSPoint(
            x: max(0, min(point.x - cellClipLeft, cellClipWidth)),
            y: max(0, min(point.y - drawY, textHeight))
        )

        let helper = makeWrappedCellLayoutHelper(attributedText: attr, containerWidth: cellClipWidth)
        var fraction: CGFloat = 0
        let charIdx = helper.layoutManager.characterIndex(
            for: localPoint,
            in: helper.textContainer,
            fractionOfDistanceBetweenInsertionPoints: &fraction
        )
        let clampedOffset = max(0, min(charIdx + (fraction >= 0.5 ? 1 : 0), nsCellText.length))
        return cell.contentRange.location + clampedOffset
    }

    private static func characterOffset(
        forPointX pointX: CGFloat,
        in cell: MarkdownTableBlock.CellSpan,
        table: MarkdownTableBlock,
        tableRect: NSRect,
        equalColWidth: CGFloat,
        currentFocusLocation: Int
    ) -> Int {
        let nsCellText = cell.text as NSString
        guard nsCellText.length > 0 else { return cell.contentRange.location }

        let rawAttrs: [NSAttributedString.Key: Any] = [.font: table.regularFont]
        let fullRawWidth = nsCellText.size(withAttributes: rawAttrs).width
        let colIdx = cell.columnIndex
        let alignment = colIdx < table.alignments.count ? table.alignments[colIdx] : .left

        let trailingPad = max(cellHorizontalPadding, activeCellTrailingReserve)
        let cellClipLeft = tableRect.minX + (CGFloat(colIdx) * equalColWidth) + cellHorizontalPadding
        let cellClipWidth = max(10, equalColWidth - cellHorizontalPadding - trailingPad)
        let cellClipRight = cellClipLeft + cellClipWidth

        let prevRawOffset = max(0, min(currentFocusLocation - cell.contentRange.location, nsCellText.length))
        let scrollX: CGFloat
        if fullRawWidth > cellClipWidth {
            let prevCaretX = prevRawOffset > 0
                ? (nsCellText.substring(to: prevRawOffset) as NSString).size(withAttributes: rawAttrs).width
                : 0
            scrollX = cellHorizontalScrollOffset(
                caretOffsetX: prevCaretX,
                contentWidth: fullRawWidth,
                cellClipWidth: cellClipWidth
            )
        } else {
            scrollX = 0
        }

        let baseDrawX = (fullRawWidth <= cellClipWidth)
            ? alignedTextStartX(
                tableStartX: tableRect.minX,
                colIdx: colIdx,
                equalColWidth: equalColWidth,
                textWidth: fullRawWidth,
                alignment: alignment,
                reserveTrailingHandle: true
            )
            : (cellClipLeft - scrollX)

        // Auto-défilement doux lorsque le pointeur approche ou dépasse les bords gauche/droit de la cellule
        if fullRawWidth > cellClipWidth {
            let edgeZone: CGFloat = 10
            if pointX > cellClipRight - edgeZone && prevRawOffset < nsCellText.length {
                let overshoot = max(0, pointX - (cellClipRight - edgeZone))
                let step = min(nsCellText.length - prevRawOffset, min(2, max(1, Int(overshoot / 42.0) + 1)))
                return cell.contentRange.location + prevRawOffset + step
            }
            if pointX < cellClipLeft + edgeZone && prevRawOffset > 0 {
                let overshoot = max(0, (cellClipLeft + edgeZone) - pointX)
                let step = min(prevRawOffset, min(2, max(1, Int(overshoot / 42.0) + 1)))
                return cell.contentRange.location + prevRawOffset - step
            }
        }

        let localOffset = nearestCharacterOffset(
            forClickOffsetX: pointX - baseDrawX,
            in: nsCellText,
            attributes: rawAttrs,
            fullWidth: fullRawWidth
        )
        return cell.contentRange.location + localOffset
    }

    private static func previousWordBoundary(from location: Int, minLocation: Int, in nsString: NSString) -> Int {
        guard location > minLocation else { return minLocation }
        let searchRange = NSRange(location: minLocation, length: location - minLocation)
        var target = minLocation
        nsString.enumerateSubstrings(in: searchRange, options: [.byWords, .reverse, .substringNotRequired]) { _, wordRange, _, stop in
            target = max(minLocation, wordRange.location)
            stop.pointee = true
        }
        return target
    }

    private static func nextWordBoundary(from location: Int, maxLocation: Int, in nsString: NSString) -> Int {
        guard location < maxLocation else { return maxLocation }
        let searchRange = NSRange(location: location, length: maxLocation - location)
        var target = maxLocation
        nsString.enumerateSubstrings(in: searchRange, options: [.byWords, .substringNotRequired]) { _, wordRange, _, stop in
            target = min(maxLocation, NSMaxRange(wordRange))
            stop.pointee = true
        }
        return target
    }

    /// Renvoie la plage du mot double-cliqué à l'intérieur de la cellule visuelle.
    static func selectionRange(forDoubleClickAt point: NSPoint, in textView: NSTextView) -> NSRange? {
        var resolvedRange: NSRange?

        forEachTableGeometry(in: textView, dirtyRect: nil) { table, tableRect, lineRects, origin, equalColWidth in
            guard resolvedRange == nil, tableRect.contains(point) else { return }

            let hit = rowAndColumn(
                at: point,
                in: table,
                tableRect: tableRect,
                lineRects: lineRects,
                origin: origin,
                equalColWidth: equalColWidth
            )

            guard let cell = hit.row?.cells.first(where: { $0.columnIndex == hit.columnIndex }) else { return }
            let renderedAttr = cell.renderedAttributedText
            let nsRenderedStr = renderedAttr.string as NSString
            guard nsRenderedStr.length > 0 else {
                resolvedRange = NSRange(location: cell.contentRange.location, length: 0)
                return
            }

            let alignment = hit.columnIndex < table.alignments.count ? table.alignments[hit.columnIndex] : .left
            let cellInnerLeft = alignedTextStartX(
                tableStartX: tableRect.minX,
                colIdx: hit.columnIndex,
                equalColWidth: equalColWidth,
                textWidth: cell.renderedWidth,
                alignment: alignment,
                reserveTrailingHandle: false
            )
            let clickOffsetX = max(0, point.x - cellInnerLeft)

            var clickedRenderedIndex = nsRenderedStr.length - 1
            for idx in 0..<nsRenderedStr.length {
                let prefixWidth = renderedAttr.attributedSubstring(from: NSRange(location: 0, length: idx + 1)).size().width
                if prefixWidth >= clickOffsetX {
                    clickedRenderedIndex = idx
                    break
                }
            }

            var matchedWordRange: NSRange?
            nsRenderedStr.enumerateSubstrings(
                in: NSRange(location: 0, length: nsRenderedStr.length),
                options: [.byWords, .substringNotRequired]
            ) { _, wordRange, _, stop in
                if clickedRenderedIndex >= wordRange.location && clickedRenderedIndex < NSMaxRange(wordRange) {
                    matchedWordRange = wordRange
                    stop.pointee = true
                }
            }

            let renderedWordRange = matchedWordRange ?? NSRange(location: 0, length: nsRenderedStr.length)
            let rawStart = cell.rawToRenderedOffsets.firstIndex(where: { $0 >= renderedWordRange.location }) ?? 0
            let rawEnd = cell.rawToRenderedOffsets.lastIndex(where: { $0 <= NSMaxRange(renderedWordRange) }) ?? (cell.text as NSString).length

            resolvedRange = NSRange(
                location: cell.contentRange.location + rawStart,
                length: max(0, rawEnd - rawStart)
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
            let bodyRectCount = max(0, lineRects.count - 2)

            var candidates: [(row: MarkdownTableBlock.RowLayout, topY: CGFloat, height: CGFloat)] = [
                (table.headerRow, tableRect.minY, max(0, headerBottomY - tableRect.minY))
            ]

            for (rowIdx, bodyRow) in table.bodyRows.enumerated() where rowIdx < bodyRectCount {
                let rect = lineRects[rowIdx + 2]
                candidates.append((bodyRow, rect.minY + origin.y, rect.height))
            }

            for candidate in candidates {
                for cell in candidate.row.cells where cell.columnIndex < table.columnCount {
                    let intersection = NSIntersectionRange(selectedRange, cell.contentRange)
                    guard intersection.length > 0 else { continue }

                    let nsCellText = cell.text as NSString
                    let renderedAttr = cell.renderedAttributedText
                    let localStart = max(0, intersection.location - cell.contentRange.location)
                    let localEnd = min(nsCellText.length, localStart + intersection.length)

                    func visualOffsetX(forRawOffset rawOffset: Int) -> CGFloat {
                        let clampedRaw = max(0, min(rawOffset, cell.rawToRenderedOffsets.count - 1))
                        let renderedIdx = min(cell.rawToRenderedOffsets[clampedRaw], renderedAttr.length)
                        guard renderedIdx > 0 else { return 0 }
                        return renderedAttr.attributedSubstring(from: NSRange(location: 0, length: renderedIdx)).size().width
                    }

                    let prefixWidth = visualOffsetX(forRawOffset: localStart)
                    let endWidth = visualOffsetX(forRawOffset: localEnd)
                    let selectionWidth = max(8, endWidth - prefixWidth)
                    let fullTextWidth = cell.renderedWidth
                    let alignment = cell.columnIndex < table.alignments.count ? table.alignments[cell.columnIndex] : .left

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

        guard let table = textStorage.attribute(.valentineTable, at: safeIndex, effectiveRange: nil) as? MarkdownTableBlock,
              let resolved = rowContaining(location: location, in: table, nsString: textStorage.string as NSString) else {
            return false
        }

        let currentRow = resolved.row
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
            if resolved.isHeader {
                if let firstBody = table.bodyRows.first, let firstCell = firstBody.cells.first {
                    moveCaret(to: NSMaxRange(firstCell.contentRange), in: textView)
                } else {
                    insertBlankRow(after: table.separatorLineRange, columnCount: table.columnCount, focusColumn: 0, in: textView)
                }
                return true
            }
            if let rIdx = resolved.bodyRowIndex {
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
            if let rIdx = resolved.bodyRowIndex {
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
            if resolved.isHeader {
                if let firstBody = table.bodyRows.first {
                    let targetCol = min(colIdx, max(0, firstBody.cells.count - 1))
                    moveCaret(to: NSMaxRange(firstBody.cells[targetCol].contentRange), in: textView)
                } else {
                    insertBlankRow(after: table.separatorLineRange, columnCount: table.columnCount, focusColumn: 0, in: textView)
                }
                return true
            }

            if let rIdx = resolved.bodyRowIndex {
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
