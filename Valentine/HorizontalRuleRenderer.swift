import AppKit

extension NSAttributedString.Key {
    static let valentineHorizontalRule = NSAttributedString.Key("ValentineHorizontalRule")
}

enum HorizontalRuleRenderer {
    static let lineHeight: CGFloat = 1.5

    /// Dessine une barre horizontale accentuée sur toute la largeur de la colonne pour chaque séparateur visible.
    static func drawRules(in textView: NSTextView, dirtyRect: NSRect) {
        guard let textStorage = textView.textStorage,
              let layoutManager = textView.layoutManager else {
            return
        }

        let fullCharRange = NSRange(location: 0, length: textStorage.length)
        guard fullCharRange.length > 0 else { return }

        let origin = textView.textContainerOrigin
        let insetX = origin.x
        let ruleWidth = textView.textContainer?.size.width ?? max(0, textView.bounds.width - (insetX * 2))
        guard ruleWidth > 0 else { return }

        let ruleColor = ValentineTypographySettings.shared.snapshot.accentColor

        textStorage.enumerateAttribute(.valentineHorizontalRule, in: fullCharRange, options: []) { value, attrRange, _ in
            guard value as? Bool == true else { return }

            // Ne jamais tracer le filet si la ligne appartient à une section repliée
            if (textStorage.attribute(.valentineFolded, at: attrRange.location, effectiveRange: nil) as? Bool) == true {
                return
            }
            if let pStyle = textStorage.attribute(.paragraphStyle, at: attrRange.location, effectiveRange: nil) as? NSParagraphStyle,
               pStyle.maximumLineHeight > 0 && pStyle.maximumLineHeight < 1.0 {
                return
            }

            let glyphRange = layoutManager.glyphRange(forCharacterRange: attrRange, actualCharacterRange: nil)
            guard glyphRange.length > 0 else { return }

            var lineCenterY: CGFloat?
            layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, _, stop in
                lineCenterY = lineRect.midY + origin.y
                stop.pointee = true
            }

            guard let centerY = lineCenterY else { return }

            let ruleRect = NSRect(
                x: insetX,
                y: centerY - (lineHeight / 2),
                width: ruleWidth,
                height: lineHeight
            )

            let margin = ceil(lineHeight) + 2
            guard ruleRect.insetBy(dx: -margin, dy: -margin).intersects(dirtyRect) else { return }

            let path = NSBezierPath(roundedRect: ruleRect, xRadius: lineHeight / 2, yRadius: lineHeight / 2)
            ruleColor.setFill()
            path.fill()
        }
    }
}
