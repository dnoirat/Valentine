import AppKit

extension NSAttributedString.Key {
    static let valentineCodeBlock = NSAttributedString.Key("ValentineCodeBlock")
}

enum CodeBlockRenderer {
    static let backgroundColor = NSColor.labelColor.withAlphaComponent(0.055)
    static let borderWidth: CGFloat = 0.5
    static let verticalPadding: CGFloat = 5
    static let cornerRadius: CGFloat = 6

    private static let codeBlockRegex = try! NSRegularExpression(
        pattern: #"(?m)^```[^\r\n]*\r?\n[\s\S]*?^```[ \t]*(?:\r?\n|\z)"#,
        options: [.anchorsMatchLines]
    )

    /// Repère les plages complètes des blocs de code clôturés (``` ... ```).
    static func findCodeBlockRanges(in text: String) -> [NSRange] {
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        return codeBlockRegex.matches(in: text, options: [], range: fullRange).map(\.range)
    }

    /// Dessine un fond teinté continu avec un filet discret de 0.5 pt sur la colonne de texte.
    static func drawBackgrounds(in textView: NSTextView, dirtyRect: NSRect) {
        guard let textStorage = textView.textStorage,
              let layoutManager = textView.layoutManager else {
            return
        }

        let fullCharRange = NSRange(location: 0, length: textStorage.length)
        guard fullCharRange.length > 0 else { return }

        let origin = textView.textContainerOrigin
        let insetX = origin.x
        let blockWidth = textView.textContainer?.size.width ?? max(0, textView.bounds.width - (insetX * 2))
        let snapshot = ValentineTypographySettings.shared.snapshot
        let fillColor = snapshot.codeFillColor
        let borderColor = snapshot.borderColor

        textView.effectiveAppearance.performAsCurrentDrawingAppearance {
            textStorage.enumerateAttribute(.valentineCodeBlock, in: fullCharRange, options: []) { value, attrRange, _ in
                        guard value as? Bool == true else { return }
                        if (textStorage.attribute(.valentineFolded, at: attrRange.location, effectiveRange: nil) as? Bool) == true {
                            return
                        }

                let glyphRange = layoutManager.glyphRange(forCharacterRange: attrRange, actualCharacterRange: nil)
                guard glyphRange.length > 0 else { return }

                var minY = CGFloat.greatestFiniteMagnitude
                var maxY = -CGFloat.greatestFiniteMagnitude
                var fallbackMinY = CGFloat.greatestFiniteMagnitude
                var fallbackMaxY = -CGFloat.greatestFiniteMagnitude

                layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, _, _ in
                    let topY = lineRect.minY + origin.y
                    let bottomY = lineRect.maxY + origin.y
                    if topY < fallbackMinY { fallbackMinY = topY }
                    if bottomY > fallbackMaxY { fallbackMaxY = bottomY }

                    if lineRect.height > 1.0 {
                        if topY < minY { minY = topY }
                        if bottomY > maxY { maxY = bottomY }
                    }
                }

                if minY >= maxY {
                    minY = fallbackMinY
                    maxY = fallbackMaxY
                }
                guard minY < maxY else { return }

                layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, _, _ in
                    let topY = lineRect.minY + origin.y
                    let bottomY = lineRect.maxY + origin.y
                    if topY < minY { minY = topY }
                    if bottomY > maxY { maxY = bottomY }
                }

                guard minY < maxY else { return }

                let rect = NSRect(
                    x: insetX,
                    y: minY - verticalPadding,
                    width: blockWidth,
                    height: (maxY - minY) + (verticalPadding * 2)
                )

                let strokeMargin = ceil(borderWidth) + 2
                guard rect.insetBy(dx: -strokeMargin, dy: -strokeMargin).intersects(dirtyRect) else { return }

                let fillPath = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
                                fillColor.setFill()
                                fillPath.fill()

                let insetRect = rect.insetBy(dx: borderWidth / 2, dy: borderWidth / 2)
                let innerRadius = max(0, cornerRadius - (borderWidth / 2))
                let strokePath = NSBezierPath(roundedRect: insetRect, xRadius: innerRadius, yRadius: innerRadius)
                strokePath.lineWidth = borderWidth
                borderColor.setStroke()
                strokePath.stroke()
            }
        }
    }
}
