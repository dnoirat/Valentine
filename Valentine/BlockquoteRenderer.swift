import AppKit 

extension NSAttributedString.Key {
    static let valentineBlockquote = NSAttributedString.Key("ValentineBlockquote")
}

enum BlockquoteRenderer {
    static let barColor = NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.85)
    static let barWidth: CGFloat = 2.5
    static let barInsetFromMargin: CGFloat = 2
    static let verticalPadding: CGFloat = 1

    /// Dessine une barre verticale rouge Olivetti sur toute la hauteur de chaque bloc de citation visible.
    static func drawBars(in textView: NSTextView, dirtyRect: NSRect) {
        guard let textStorage = textView.textStorage,
              let layoutManager = textView.layoutManager else {
            return
        }

        let fullCharRange = NSRange(location: 0, length: textStorage.length)
        guard fullCharRange.length > 0 else { return }

        let origin = textView.textContainerOrigin
        let insetX = textView.textContainerInset.width

        // Regroupe les plages de citations consécutives (séparées uniquement par un retour à la ligne)
        var quoteRanges: [NSRange] = []
        textStorage.enumerateAttribute(.valentineBlockquote, in: fullCharRange, options: []) { value, attrRange, _ in
            guard value as? Bool == true else { return }

            if let last = quoteRanges.last {
                let gapLocation = NSMaxRange(last)
                let gapLength = attrRange.location - gapLocation
                if gapLength >= 0 && gapLength <= 1 {
                    let gapText = (textStorage.string as NSString).substring(with: NSRange(location: gapLocation, length: gapLength))
                    if gapText.trimmingCharacters(in: .newlines).isEmpty {
                        quoteRanges[quoteRanges.count - 1] = NSRange(
                            location: last.location,
                            length: NSMaxRange(attrRange) - last.location
                        )
                        return
                    }
                }
            }
            quoteRanges.append(attrRange)
        }

        for range in quoteRanges {
            let glyphRange = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { return }

            var minY = CGFloat.greatestFiniteMagnitude
            var maxY = -CGFloat.greatestFiniteMagnitude

            layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, _, _ in
                let topY = lineRect.minY + origin.y
                let bottomY = lineRect.maxY + origin.y
                if topY < minY { minY = topY }
                if bottomY > maxY { maxY = bottomY }
            }

            guard minY < maxY else { continue }

            let barRect = NSRect(
                x: insetX + barInsetFromMargin,
                y: minY + verticalPadding,
                width: barWidth,
                height: max(0, (maxY - minY) - (verticalPadding * 2))
            )

            guard barRect.intersects(dirtyRect) else { continue }

            let path = NSBezierPath(roundedRect: barRect, xRadius: barWidth / 2, yRadius: barWidth / 2)
            barColor.setFill()
            path.fill()
        }
    }
}
