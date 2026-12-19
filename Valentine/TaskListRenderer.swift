import AppKit

struct ValentineTaskItem {
    let lineRange: NSRange
    let checkboxRange: NSRange
    let contentRange: NSRange
    let isChecked: Bool
}

enum TaskListRenderer {
    private static let taskLineRegex = try! NSRegularExpression(
        pattern: #"^([ \t]*(?:>[ \t]*)*[ \t]*[-*+][ \t]+)(\[([ xX])\])([ \t]*.*)$"#,
        options: [.anchorsMatchLines]
    )

    private static let taskPrefixInspectRegex = try! NSRegularExpression(
        pattern: #"^([ \t]*(?:>[ \t]*)*)([ \t]*)([-*+])[ \t]+\[([ xX])\]"#
    )

    private static let quotePrefixRegex = try! NSRegularExpression(
        pattern: #"^([ \t]*(?:>[ \t]*)*)([ \t]*)"#
    )

    static func findTaskItems(in text: String, within range: NSRange? = nil) -> [ValentineTaskItem] {
        let nsText = text as NSString
        guard nsText.length > 0 else { return [] }

        let targetRange = range ?? NSRange(location: 0, length: nsText.length)
        let codeBlocks = CodeBlockRenderer.findCodeBlockRanges(in: text)
        let matches = taskLineRegex.matches(in: text, options: [], range: targetRange)

        var items: [ValentineTaskItem] = []
        for match in matches {
            let lineRange = match.range
            if codeBlocks.contains(where: { NSIntersectionRange($0, lineRange).length > 0 }) {
                continue
            }

            let checkboxRange = match.range(at: 2)
            let stateChar = nsText.substring(with: match.range(at: 3))
            let contentRange = match.range(at: 4)
            let isChecked = (stateChar == "x" || stateChar == "X")

            items.append(
                ValentineTaskItem(
                    lineRange: lineRange,
                    checkboxRange: checkboxRange,
                    contentRange: contentRange,
                    isChecked: isChecked
                )
            )
        }
        return items
    }

    private static func checkboxFrame(
        for item: ValentineTaskItem,
        in layoutManager: NSLayoutManager,
        origin: NSPoint,
        baseFont: NSFont,
        boxSize: CGFloat,
        tokenWidth: CGFloat
    ) -> NSRect? {
        let glyphIndex = layoutManager.glyphIndexForCharacter(at: item.checkboxRange.location)
        guard glyphIndex < layoutManager.numberOfGlyphs else { return nil }

        let lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil, withoutAdditionalLayout: true)
        let charLocation = layoutManager.location(forGlyphAt: glyphIndex)
        let baselineOffset = layoutManager.defaultBaselineOffset(for: baseFont)

        // Coordonnées AppKit inversées (Y vers le bas) :
        // la ligne de base est à lineRect.minY + baselineOffset, et le centre optique des minuscules est à -xHeight / 2.
        let opticalCenterY = origin.y + lineRect.minY + baselineOffset - (baseFont.xHeight * 0.5)
        let boxX = origin.x + lineRect.minX + charLocation.x + max(0, (tokenWidth - boxSize) / 2)
        let boxY = opticalCenterY - (boxSize / 2)

        return NSRect(x: round(boxX), y: round(boxY), width: boxSize, height: boxSize)
    }

    static func drawCheckboxes(in textView: NSTextView, dirtyRect: NSRect) {
        guard let storage = textView.textStorage,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer,
              storage.length > 0 else { return }

        let fullText = storage.string
        let origin = textView.textContainerOrigin
        let visibleContainerRect = dirtyRect.offsetBy(dx: -origin.x, dy: -origin.y)
        let visibleGlyphRange = layoutManager.glyphRange(forBoundingRectWithoutAdditionalLayout: visibleContainerRect, in: textContainer)
        let visibleCharRange = layoutManager.characterRange(forGlyphRange: visibleGlyphRange, actualGlyphRange: nil)
        guard visibleCharRange.length > 0 else { return }

        let nsText = fullText as NSString
        let expandedRange = nsText.lineRange(for: visibleCharRange)
        let items = findTaskItems(in: fullText, within: expandedRange)
        guard !items.isEmpty else { return }

        let snapshot = ValentineTypographySettings.shared.snapshot
        let checkedFillColor = ValentinePalette.olivettiRedNS
        let checkmarkStrokeColor: NSColor = .white

        let boxSize: CGFloat = max(13, round(snapshot.fontSize * 0.86))
        let baseFont = snapshot.fontFamily.makeFont(size: snapshot.fontSize, weight: .regular)
        let charWidth = baseFont.advancement(forGlyph: NSGlyph(32)).width
        let tokenWidth = charWidth * 3

        for item in items {
            if (storage.attribute(.valentineFolded, at: item.lineRange.location, effectiveRange: nil) as? Bool) == true {
                continue
            }

            guard let boxRect = checkboxFrame(
                for: item,
                in: layoutManager,
                origin: origin,
                baseFont: baseFont,
                boxSize: boxSize,
                tokenWidth: tokenWidth
            ), boxRect.intersects(dirtyRect) else { continue }

            let path = NSBezierPath(roundedRect: boxRect, xRadius: 3.5, yRadius: 3.5)
            if item.isChecked {
                checkedFillColor.setFill()
                path.fill()

                let checkPath = NSBezierPath()
                checkPath.lineWidth = 1.65
                checkPath.lineCapStyle = .round
                checkPath.lineJoinStyle = .round
                checkPath.move(to: NSPoint(x: boxRect.minX + boxSize * 0.24, y: boxRect.midY + boxSize * 0.02))
                checkPath.line(to: NSPoint(x: boxRect.minX + boxSize * 0.43, y: boxRect.minY + boxSize * 0.72))
                checkPath.line(to: NSPoint(x: boxRect.minX + boxSize * 0.77, y: boxRect.minY + boxSize * 0.28))

                checkmarkStrokeColor.setStroke()
                checkPath.stroke()
            } else {
                snapshot.textColor.withAlphaComponent(0.45).setStroke()
                path.lineWidth = 1.25
                path.stroke()
            }
        }
    }

    static func taskItemForCheckboxClick(at point: NSPoint, in textView: NSTextView) -> ValentineTaskItem? {
        guard let storage = textView.textStorage,
              let layoutManager = textView.layoutManager,
              storage.length > 0 else { return nil }

        let origin = textView.textContainerOrigin
        let fullText = storage.string
        let snapshot = ValentineTypographySettings.shared.snapshot
        let boxSize: CGFloat = max(13, round(snapshot.fontSize * 0.86))
        let baseFont = snapshot.fontFamily.makeFont(size: snapshot.fontSize, weight: .regular)
        let charWidth = baseFont.advancement(forGlyph: NSGlyph(32)).width
        let tokenWidth = charWidth * 3

        for item in findTaskItems(in: fullText) {
            if (storage.attribute(.valentineFolded, at: item.lineRange.location, effectiveRange: nil) as? Bool) == true {
                continue
            }

            guard let boxRect = checkboxFrame(
                for: item,
                in: layoutManager,
                origin: origin,
                baseFont: baseFont,
                boxSize: boxSize,
                tokenWidth: tokenWidth
            ) else { continue }

            let hitRect = boxRect.insetBy(dx: -4, dy: -4)
            if hitRect.contains(point) {
                return item
            }
        }
        return nil
    }

    @discardableResult
        static func toggleTaskItem(_ item: ValentineTaskItem, in textView: NSTextView) -> Bool {
            guard let storage = textView.textStorage,
                  NSMaxRange(item.checkboxRange) <= storage.length else { return false }

            let replacement = item.isChecked ? "[ ]" : "[x]"
            guard textView.shouldChangeText(in: item.checkboxRange, replacementString: replacement) else {
                return false
            }

            let scrollView = textView.enclosingScrollView
            let clipView = scrollView?.contentView
            let savedScrollOrigin = clipView?.bounds.origin
            let lockableClip = clipView as? ValentineLockableClipView

            // Verrouiller la position verticale pendant la réécriture de la case et le re-highlighting
            if let savedScrollOrigin {
                lockableClip?.lockedOriginY = savedScrollOrigin.y
            }

            // Si le curseur était resté en haut (ex. à 0 après ouverture), le placer en fin de contenu de la tâche cochée
            // pour éviter qu'un scrollRangeToVisible ultérieur ne ramène la vue en haut du document.
            let currentSel = textView.selectedRange()
            let isSelectionVisible: Bool = {
                guard let layoutManager = textView.layoutManager,
                      let clipView else { return false }
                let safeLoc = min(currentSel.location, max(0, storage.length - 1))
                let glyphIndex = layoutManager.glyphIndexForCharacter(at: safeLoc)
                let lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil, withoutAdditionalLayout: true)
                let viewY = lineRect.midY + textView.textContainerOrigin.y
                return clipView.bounds.contains(NSPoint(x: clipView.bounds.midX, y: viewY))
            }()

            storage.beginEditing()
            storage.replaceCharacters(in: item.checkboxRange, with: replacement)
            storage.endEditing()

            if !isSelectionVisible {
                let targetCursor = min(NSMaxRange(item.contentRange), storage.length)
                textView.setSelectedRange(NSRange(location: targetCursor, length: 0))
            }

            textView.didChangeText()

            // Restaurer et déverrouiller le scroll après le cycle courant
            DispatchQueue.main.async {
                lockableClip?.lockedOriginY = nil
                if let scrollView, let clipView, let savedScrollOrigin {
                    let minScrollY = -clipView.contentInsets.top
                    let maxScrollY = max(minScrollY, textView.bounds.height - clipView.bounds.height + clipView.contentInsets.bottom)
                    let clampedY = min(max(savedScrollOrigin.y, minScrollY), maxScrollY)
                    clipView.setBoundsOrigin(NSPoint(x: savedScrollOrigin.x, y: clampedY))
                    scrollView.reflectScrolledClipView(clipView)
                }
            }
            textView.needsDisplay = true

            guard ValentineTypographySettings.shared.isTaskAutoSortEnabled else {
                return true
            }

            let anchorLocation = item.lineRange.location

            // Court délai (280 ms) pour voir la case se cocher en rouge avant le glissement
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [weak textView] in
                guard let textView, let storage = textView.textStorage, storage.length > 0 else { return }

                let clipView = textView.enclosingScrollView?.contentView
                let savedScrollOrigin = clipView?.bounds.origin
                let lockableClip = clipView as? ValentineLockableClipView
                if let savedScrollOrigin {
                    lockableClip?.lockedOriginY = savedScrollOrigin.y
                }

                if let movedRange = sortTaskListBlock(containingLineAt: anchorLocation, in: textView) {
                    textView.didChangeText()

                    DispatchQueue.main.async {
                        lockableClip?.lockedOriginY = nil
                        if let scrollView = textView.enclosingScrollView, let clipView, let savedScrollOrigin {
                            let minScrollY = -clipView.contentInsets.top
                            let maxScrollY = max(
                                minScrollY,
                                textView.bounds.height - clipView.bounds.height + clipView.contentInsets.bottom
                            )
                            let clampedY = min(max(savedScrollOrigin.y, minScrollY), maxScrollY)
                            clipView.setBoundsOrigin(NSPoint(x: savedScrollOrigin.x, y: clampedY))
                            scrollView.reflectScrolledClipView(clipView)
                        }
                    }

                    (textView as? ValentineTextView)?.flashMovedTaskGroup(at: movedRange)
                } else {
                    lockableClip?.lockedOriginY = nil
                }
            }

            return true
        }

    // MARK: - Tri automatique des listes de tâches

    private struct ParsedTaskLine {
        let fullLineRange: NSRange
        let contentText: String
        let newlineSuffix: String
        let quoteDepth: Int
        let indentColumns: Int
        let isTask: Bool
        let isChecked: Bool
        let isBlank: Bool
    }

    private struct TaskEntryGroup {
        let isChecked: Bool
        let lines: [ParsedTaskLine]
    }

    /// Trie le bloc contigu de tâches autour de `anchorLocation` :
        /// les tâches non cochées remontent en haut, les tâches cochées descendent en bas,
        /// en conservant leur ordre relatif et leurs éventuelles sous-lignes indentées.
        /// Retourne la nouvelle plage `NSRange` du groupe contenant `anchorLocation` s'il a été déplacé.
        @discardableResult
        static func sortTaskListBlock(containingLineAt anchorLocation: Int, in textView: NSTextView) -> NSRange? {
            guard let storage = textView.textStorage, storage.length > 0 else { return nil }
            let nsText = storage.string as NSString
            let clampedLoc = min(max(0, anchorLocation), nsText.length - 1)
            let anchorLineRange = nsText.lineRange(for: NSRange(location: clampedLoc, length: 0))

            guard let anchorParsed = parseLine(anchorLineRange, in: nsText), anchorParsed.isTask else {
                return nil
            }

            let targetQuoteDepth = anchorParsed.quoteDepth
            let targetIndent = anchorParsed.indentColumns

            // 1. Remonter jusqu'au début du bloc de tâches du même niveau
            var blockStart = anchorLineRange.location
            var scanBackPos = anchorLineRange.location
            while scanBackPos > 0 {
                let prevRange = nsText.lineRange(for: NSRange(location: scanBackPos - 1, length: 0))
                guard let prev = parseLine(prevRange, in: nsText) else { break }
                if prev.isBlank || prev.quoteDepth != targetQuoteDepth || prev.indentColumns < targetIndent {
                    break
                }
                if prev.indentColumns == targetIndent && !prev.isTask {
                    break
                }
                blockStart = prevRange.location
                scanBackPos = prevRange.location
            }

            // 2. Descendre jusqu'à la fin du bloc (en incluant les sous-lignes indentées de la dernière tâche)
            var blockEnd = NSMaxRange(anchorLineRange)
            var scanForwardPos = blockEnd
            while scanForwardPos < nsText.length {
                let nextRange = nsText.lineRange(for: NSRange(location: scanForwardPos, length: 0))
                guard let next = parseLine(nextRange, in: nsText) else { break }
                if next.isBlank || next.quoteDepth != targetQuoteDepth || next.indentColumns < targetIndent {
                    break
                }
                if next.indentColumns == targetIndent && !next.isTask {
                    break
                }
                blockEnd = NSMaxRange(nextRange)
                scanForwardPos = blockEnd
            }

            let blockRange = NSRange(location: blockStart, length: blockEnd - blockStart)
            guard blockRange.length > 0 else { return nil }

            // 3. Découper le bloc en groupes (tâche principale + ses sous-lignes éventuelles)
            var allLines: [ParsedTaskLine] = []
            var pos = blockStart
            while pos < blockEnd {
                let lr = nsText.lineRange(for: NSRange(location: pos, length: 0))
                if let parsed = parseLine(lr, in: nsText) {
                    allLines.append(parsed)
                }
                pos = NSMaxRange(lr)
            }

            var groups: [TaskEntryGroup] = []
            var idx = 0
            while idx < allLines.count {
                let current = allLines[idx]
                guard current.isTask && current.indentColumns == targetIndent else {
                    return nil
                }

                var groupLines = [current]
                var subIdx = idx + 1
                while subIdx < allLines.count && allLines[subIdx].indentColumns > targetIndent {
                    groupLines.append(allLines[subIdx])
                    subIdx += 1
                }

                groups.append(TaskEntryGroup(isChecked: current.isChecked, lines: groupLines))
                idx = subIdx
            }

            guard groups.count > 1 else { return nil }

            let uncheckedGroups = groups.filter { !$0.isChecked }
            let checkedGroups = groups.filter { $0.isChecked }
            let sortedGroups = uncheckedGroups + checkedGroups

            let orderChanged = zip(groups, sortedGroups).contains { lhs, rhs in
                lhs.lines.first?.fullLineRange.location != rhs.lines.first?.fullLineRange.location
            }
            guard orderChanged else { return nil }

            let originalSuffixes = allLines.map(\.newlineSuffix)
            let flattenedLines = sortedGroups.flatMap(\.lines)
            guard flattenedLines.count == originalSuffixes.count else { return nil }

            // 4. Reconstruire le bloc trié en calculant la nouvelle plage exacte du groupe déplacé
            var sortedBlockString = ""
            var currentUTF16Offset = 0
            var movedGroupRange: NSRange?
            var lineCursor = 0

            for group in sortedGroups {
                let groupStartOffset = currentUTF16Offset
                let containsAnchor = group.lines.contains { $0.fullLineRange.location == anchorLineRange.location }
                var lastSuffixLength = 0

                for line in group.lines {
                    let suffix = originalSuffixes[lineCursor]
                    let renderedLine = line.contentText + suffix
                    sortedBlockString += renderedLine
                    currentUTF16Offset += (renderedLine as NSString).length
                    lastSuffixLength = (suffix as NSString).length
                    lineCursor += 1
                }

                if containsAnchor {
                    let rawGroupLength = currentUTF16Offset - groupStartOffset
                    let trimmedLength = max(1, rawGroupLength - lastSuffixLength)
                    movedGroupRange = NSRange(location: blockStart + groupStartOffset, length: trimmedLength)
                }
            }

            let previousSelection = textView.selectedRange()
            guard textView.shouldChangeText(in: blockRange, replacementString: sortedBlockString) else {
                return nil
            }

            storage.beginEditing()
            storage.replaceCharacters(in: blockRange, with: sortedBlockString)
            storage.endEditing()

            if NSLocationInRange(previousSelection.location, blockRange) || previousSelection.location == NSMaxRange(blockRange) {
                let safeCursor = min(previousSelection.location, storage.length)
                textView.setSelectedRange(NSRange(location: safeCursor, length: 0))
            }

            return movedGroupRange
        }
    private static func parseLine(_ lineRange: NSRange, in nsText: NSString) -> ParsedTaskLine? {
        guard lineRange.length > 0, NSMaxRange(lineRange) <= nsText.length else { return nil }
        let rawLine = nsText.substring(with: lineRange) as NSString

        var contentLen = rawLine.length
        while contentLen > 0 {
            let ch = rawLine.character(at: contentLen - 1)
            if ch == 10 || ch == 13 {
                contentLen -= 1
            } else {
                break
            }
        }

        let contentText = rawLine.substring(to: contentLen)
        let newlineSuffix = rawLine.substring(from: contentLen)
        let isBlank = contentText.trimmingCharacters(in: .whitespaces).isEmpty

        let nsContent = contentText as NSString
        let contentSearchRange = NSRange(location: 0, length: nsContent.length)

        var quoteDepth = 0
        var indentColumns = 0
        if let qMatch = quotePrefixRegex.firstMatch(in: contentText, range: contentSearchRange) {
            let qStr = nsContent.substring(with: qMatch.range(at: 1))
            let iStr = nsContent.substring(with: qMatch.range(at: 2))
            quoteDepth = qStr.reduce(0) { $0 + ($1 == ">" ? 1 : 0) }
            indentColumns = iStr.reduce(into: 0) { count, ch in
                count += (ch == "\t") ? 2 : 1
            }
        }

        if let tMatch = taskPrefixInspectRegex.firstMatch(in: contentText, range: contentSearchRange) {
            let stateChar = nsContent.substring(with: tMatch.range(at: 4))
            let isChecked = (stateChar == "x" || stateChar == "X")
            return ParsedTaskLine(
                fullLineRange: lineRange,
                contentText: contentText,
                newlineSuffix: newlineSuffix,
                quoteDepth: quoteDepth,
                indentColumns: indentColumns,
                isTask: true,
                isChecked: isChecked,
                isBlank: isBlank
            )
        }

        return ParsedTaskLine(
            fullLineRange: lineRange,
            contentText: contentText,
            newlineSuffix: newlineSuffix,
            quoteDepth: quoteDepth,
            indentColumns: indentColumns,
            isTask: false,
            isChecked: false,
            isBlank: isBlank
        )
    }
}

