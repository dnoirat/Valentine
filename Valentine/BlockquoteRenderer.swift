import AppKit

extension NSAttributedString.Key {
    static let valentineBlockquote = NSAttributedString.Key("ValentineBlockquote")
}

enum BlockquoteRenderer {
    nonisolated static let barWidth: CGFloat = 6.0 //épaisseur des barres verticales
    nonisolated static let barInsetFromMargin: CGFloat = 2
    nonisolated static let indentPerLevel: CGFloat = 18
    nonisolated static let verticalPadding: CGFloat = 1

    /// Dessine les barres verticales accentuées pour chaque niveau d'imbrication des citations visibles
    /// (niveau 1 = couleur H1, niveau 2 = couleur H2, ..., niveau 6 = couleur H6).
    static func drawBars(in textView: NSTextView, dirtyRect: NSRect) {
        guard let textStorage = textView.textStorage,
              let layoutManager = textView.layoutManager else {
            return
        }

        let fullCharRange = NSRange(location: 0, length: textStorage.length)
        guard fullCharRange.length > 0 else { return }

        let nsString = textStorage.string as NSString
        let origin = textView.textContainerOrigin
        let insetX = origin.x

        let snapshot = ValentineTypographySettings.shared.snapshot
        let referenceFont = snapshot.fontFamily.makeFont(size: snapshot.fontSize, weight: .regular)
        let minimumLineHeight = ceil(referenceFont.ascender - referenceFont.descender + referenceFont.leading) + snapshot.lineSpacing

        // Regroupe les plages contiguës appartenant au même niveau minimum de citation
        var leveledRanges: [(range: NSRange, depth: Int)] = []
        textStorage.enumerateAttribute(.valentineBlockquote, in: fullCharRange, options: []) { value, attrRange, _ in
            let depth: Int
            if let intDepth = value as? Int, intDepth > 0 {
                depth = intDepth
            } else if value as? Bool == true {
                depth = 1
            } else {
                return
            }

            if let last = leveledRanges.last, last.depth == depth {
                let gapLocation = NSMaxRange(last.range)
                let gapLength = attrRange.location - gapLocation
                if gapLength >= 0 && gapLength <= 1 {
                    let gapText = nsString.substring(with: NSRange(location: gapLocation, length: gapLength))
                    if gapText.trimmingCharacters(in: .newlines).isEmpty {
                        leveledRanges[leveledRanges.count - 1].range = NSRange(
                            location: last.range.location,
                            length: NSMaxRange(attrRange) - last.range.location
                        )
                        return
                    }
                }
            }
            leveledRanges.append((range: attrRange, depth: depth))
        }

        for item in leveledRanges {
            let glyphRange = layoutManager.glyphRange(forCharacterRange: item.range, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { continue }

            var minY = CGFloat.greatestFiniteMagnitude
            var maxY = -CGFloat.greatestFiniteMagnitude

            layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, _, _ in
                let topY = lineRect.minY + origin.y
                let bottomY = lineRect.maxY + origin.y
                if topY < minY { minY = topY }
                if bottomY > maxY { maxY = bottomY }
            }

            guard minY < maxY else { continue }

            if (maxY - minY) < minimumLineHeight {
                maxY = minY + minimumLineHeight
            }

            let clampedDepth = min(max(1, item.depth), 6)
            for level in 0..<clampedDepth {
                let barX = insetX + barInsetFromMargin + (CGFloat(level) * indentPerLevel)
                let barRect = NSRect(
                    x: barX,
                    y: minY + verticalPadding,
                    width: barWidth,
                    height: max(0, (maxY - minY) - (verticalPadding * 2))
                )

                guard barRect.intersects(dirtyRect) else { continue }

                let levelColor = ValentinePalette.blockquoteBarNS(forLevel: level + 1)
                levelColor.withAlphaComponent(0.90).setFill()
                let path = NSBezierPath(roundedRect: barRect, xRadius: barWidth / 2, yRadius: barWidth / 2)
                path.fill()
            }
        }
    }
}
