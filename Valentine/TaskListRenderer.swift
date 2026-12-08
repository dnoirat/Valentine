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
        let checkedFillColor = snapshot.usesThemedAccents ? snapshot.accentColor : snapshot.syntaxColor
        let checkmarkStrokeColor: NSColor = {
            switch snapshot.backgroundPreset {
            case .dosBlue:
                return NSColor(calibratedRed: 0.0, green: 0.0, blue: 0.667, alpha: 1.0)
            case .wordStar:
                return .black
            case .greenPhosphor:
                return NSColor(calibratedRed: 0.020, green: 0.047, blue: 0.024, alpha: 1.0)
            case .amberTerminal:
                return NSColor(calibratedRed: 0.059, green: 0.035, blue: 0.008, alpha: 1.0)
            default:
                return snapshot.backgroundPreset.isDark ? NSColor(calibratedWhite: 0.12, alpha: 1.0) : .white
            }
        }()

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
        if textView.shouldChangeText(in: item.checkboxRange, replacementString: replacement) {
            storage.replaceCharacters(in: item.checkboxRange, with: replacement)
            textView.didChangeText()
            textView.needsDisplay = true
            return true
        }
        return false
    }
}
