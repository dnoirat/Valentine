import AppKit 

final class MarkdownHighlighter {
    private let baseFont = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
    private let boldFont = NSFont.monospacedSystemFont(ofSize: 15, weight: .bold)
    private let italicFont: NSFont = {
        let descriptor = NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
            .fontDescriptor.withSymbolicTraits(.italic)
        return NSFont(descriptor: descriptor, size: 15) ?? NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
    }()

    private let hiddenMarkerFont = NSFont.systemFont(ofSize: 0.01)
    private let textColor = NSColor.textColor
    private let syntaxColor = NSColor.tertiaryLabelColor
    private let secondaryColor = NSColor.secondaryLabelColor
    private let accentColor = NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 1.0)
    private let highlightFillColor = NSColor(calibratedRed: 0.85, green: 0.18, blue: 0.16, alpha: 0.14)
    private let codeFillColor = NSColor.quaternaryLabelColor

    private let defaultParagraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 6
        style.lineBreakMode = .byWordWrapping
        return style
    }()

    private let codeBlockParagraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 6
        style.lineBreakMode = .byWordWrapping
        style.firstLineHeadIndent = 16
        style.headIndent = 16
        style.tailIndent = -16
        return style
    }()

    private let blockquoteParagraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 6
        style.lineBreakMode = .byWordWrapping
        style.firstLineHeadIndent = 16
        style.headIndent = 16
        return style
    }()

    func highlight(_ textStorage: NSTextStorage, selectedRange: NSRange? = nil) {
        let fullRange = NSRange(location: 0, length: textStorage.length)
        let text = textStorage.string
        let activeLineRange = activeLineRange(in: text, selectedRange: selectedRange)

        textStorage.beginEditing()

        // 1. Style de base et remise à zéro des attributs dynamiques
        textStorage.setAttributes([
            .font: baseFont,
            .foregroundColor: textColor,
            .paragraphStyle: defaultParagraphStyle,
            .strikethroughStyle: 0,
            .underlineStyle: 0,
            .valentineCodeBlock: false,
            .valentineBlockquote: false
        ], range: fullRange)
        textStorage.removeAttribute(.link, range: fullRange)

        // 2. Blocs de code clôturés (``` ... ```) — indentés à l'intérieur du cadre
        let codeBlockRanges = CodeBlockRenderer.findCodeBlockRanges(in: text)
        for blockRange in codeBlockRanges {
            textStorage.addAttributes([
                .font: baseFont,
                .foregroundColor: secondaryColor,
                .paragraphStyle: codeBlockParagraphStyle,
                .strikethroughStyle: 0,
                .underlineStyle: 0,
                .valentineCodeBlock: true
            ], range: blockRange)
        }

        // 3. Titres (# Titre)
        applyRegex(#"^(#{1,6})([ \t]+)(.*)$"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            let hashesRange = match.range(at: 1)
            let spaceRange = match.range(at: 2)
            let titleTextRange = match.range(at: 3)

            let level = hashesRange.length
            let size: CGFloat = max(16, 26 - CGFloat(level * 2))
            let headingFont = NSFont.monospacedSystemFont(ofSize: size, weight: .bold)

            textStorage.addAttribute(.font, value: headingFont, range: titleTextRange)

            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: activeLineRange)
            if reveal {
                textStorage.addAttribute(.font, value: headingFont, range: hashesRange)
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: hashesRange)
            } else {
                hideRange(hashesRange, in: textStorage)
                hideRange(spaceRange, in: textStorage)
            }
        }

        // 4. Règles horizontales (---, ***, ___)
        applyRegex(#"^[ \t]*([-*_])(?:\s*\1){2,}[ \t]*$"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: match.range)
        }

        // 5. Listes à puces (- / * / +) — espace conservé après la puce
        applyRegex(#"^([ \t]*)([-*+])([ \t]+)(.*)$"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            let bulletRange = match.range(at: 2)
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: bulletRange)
        }

        // 6. Listes numérotées (1. )
        applyRegex(#"^([ \t]*\d+\.)([ \t]+)(.*)$"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: match.range(at: 1))
        }

        // 7. Citations (> texte) — barre verticale + retrait + masquage de "> " hors ligne active
        applyRegex(#"^(>)([ \t]+)(.*)$"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            let markerRange = match.range(at: 1)
            let spaceRange = match.range(at: 2)
            let contentRange = match.range(at: 3)
            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: activeLineRange)

            textStorage.addAttributes([
                .valentineBlockquote: true,
                .paragraphStyle: self.blockquoteParagraphStyle
            ], range: match.range)

            textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: contentRange)

            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: markerRange)
            } else {
                hideRange(markerRange, in: textStorage)
                hideRange(spaceRange, in: textStorage)
            }
        }

        // 8. Définitions de notes de bas de page ([^1]: note)
        applyRegex(#"^(\[\^[^\]]+\]:)(.*)$"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: match.range(at: 1))
            textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: match.range(at: 2))
        }

        // 9. Références inline de notes de bas de page ([^1]) hors définition
        applyRegex(#"(\[\^[^\]]+\])(?!:)"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: match.range(at: 1))
            textStorage.addAttribute(.font, value: NSFont.monospacedSystemFont(ofSize: 13, weight: .bold), range: match.range(at: 1))
        }

        // 10. Liens ([texte](url)) — rouge Olivetti + cliquable
        applyRegex(#"(\[)([^\]]+)(\]\()([^)\s]+)(\))"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            let fullLinkRange = match.range(at: 0)
            let openBracket = match.range(at: 1)
            let labelRange = match.range(at: 2)
            let middleAndUrlRange = NSRange(
                location: match.range(at: 3).location,
                length: NSMaxRange(match.range(at: 5)) - match.range(at: 3).location
            )
            let urlString = (text as NSString).substring(with: match.range(at: 4))

            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: labelRange)
            textStorage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: labelRange)

            if let url = URL(string: urlString) {
                textStorage.addAttribute(.link, value: url, range: fullLinkRange)
            }

            let reveal = shouldRevealMarkers(for: fullLinkRange, selectedRange: selectedRange, activeLineRange: activeLineRange)
            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openBracket)
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: match.range(at: 3))
                textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: match.range(at: 4))
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: match.range(at: 5))
            } else {
                hideRange(openBracket, in: textStorage)
                hideRange(middleAndUrlRange, in: textStorage)
            }
        }

        // 11. Surlignage (==texte==)
        applyRegex(#"(==)([^=\n]+)(==)"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)
            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: activeLineRange)

            textStorage.addAttribute(.backgroundColor, value: self.highlightFillColor, range: contentRange)
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: contentRange)

            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
            } else {
                hideRange(openMarker, in: textStorage)
                hideRange(closeMarker, in: textStorage)
            }
        }

        // 12. Biffé (~~texte~~)
        applyRegex(#"(~~)([^~\n]+)(~~)"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)
            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: activeLineRange)

            textStorage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: contentRange)
            textStorage.addAttribute(.foregroundColor, value: self.secondaryColor, range: contentRange)

            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
            } else {
                hideRange(openMarker, in: textStorage)
                hideRange(closeMarker, in: textStorage)
            }
        }

        // 13. Gras (**texte**)
        applyRegex(#"(\*\*)([^\*\n]+?)(\*\*)"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)
            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: activeLineRange)

            textStorage.addAttribute(.font, value: self.boldFont, range: contentRange)

            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
            } else {
                hideRange(openMarker, in: textStorage)
                hideRange(closeMarker, in: textStorage)
            }
        }

        // 14. Italique (*texte* ou _texte_)
        applyRegex(#"(?<!\*|_)(\*|_)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s)(\1)(?!\*|_)"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            let openMarker = match.range(at: 1)
            let contentRange = match.range(at: 2)
            let closeMarker = match.range(at: 3)
            let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: activeLineRange)

            textStorage.addAttribute(.font, value: self.italicFont, range: contentRange)

            if reveal {
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
                textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
            } else {
                hideRange(openMarker, in: textStorage)
                hideRange(closeMarker, in: textStorage)
            }
        }

        // 15. Code inline (`code`)
        applyRegex(#"(?<!`)`([^`\n]+)`(?!`)"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
            textStorage.addAttribute(.foregroundColor, value: self.accentColor, range: match.range(at: 0))
            textStorage.addAttribute(.backgroundColor, value: self.codeFillColor, range: match.range(at: 0))
        }

        // 16. Commentaires (%%texte%%) — balises masquées hors sélection, texte visible en gris clair
                applyRegex(#"(%%)([\s\S]+?)(%%)"#, to: textStorage, in: text, excluding: codeBlockRanges) { match in
                    let openMarker = match.range(at: 1)
                    let commentBodyRange = match.range(at: 2)
                    let closeMarker = match.range(at: 3)
                    let reveal = shouldRevealMarkers(for: match.range, selectedRange: selectedRange, activeLineRange: activeLineRange)

                    // Le texte du commentaire reste toujours visible en gris clair
                    textStorage.addAttributes([
                        .font: self.italicFont,
                        .foregroundColor: self.secondaryColor
                    ], range: commentBodyRange)

                    if reveal {
                        textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: openMarker)
                        textStorage.addAttribute(.foregroundColor, value: self.syntaxColor, range: closeMarker)
                    } else {
                        hideRange(openMarker, in: textStorage)
                        hideRange(closeMarker, in: textStorage)
                    }
                }

        textStorage.endEditing()
    }

    private func activeLineRange(in text: String, selectedRange: NSRange?) -> NSRange? {
        guard let selectedRange = selectedRange, !text.isEmpty else { return nil }
        let nsText = text as NSString
        let safeLocation = min(max(0, selectedRange.location), nsText.length)
        return nsText.lineRange(for: NSRange(location: safeLocation, length: 0))
    }

    private func shouldRevealMarkers(for elementRange: NSRange, selectedRange: NSRange?, activeLineRange: NSRange?) -> Bool {
        if let selectedRange = selectedRange {
            let expandedSelection = NSRange(
                location: max(0, selectedRange.location - 1),
                length: selectedRange.length + 2
            )
            if NSIntersectionRange(elementRange, expandedSelection).length > 0 {
                return true
            }
        }
        if let activeLineRange = activeLineRange, NSIntersectionRange(elementRange, activeLineRange).length > 0 {
            return true
        }
        return false
    }

    private func hideRange(_ range: NSRange, in textStorage: NSTextStorage) {
        guard range.length > 0, NSMaxRange(range) <= textStorage.length else { return }
        textStorage.addAttributes([
            .font: hiddenMarkerFont,
            .foregroundColor: NSColor.clear
        ], range: range)
    }

    private func applyRegex(
        _ pattern: String,
        to storage: NSTextStorage,
        in text: String,
        excluding excludedRanges: [NSRange],
        handler: (NSTextCheckingResult) -> Void
    ) {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else { return }
        let range = NSRange(location: 0, length: (text as NSString).length)
        regex.enumerateMatches(in: text, options: [], range: range) { match, _, _ in
            guard let match = match else { return }
            let intersectsExcluded = excludedRanges.contains { NSIntersectionRange($0, match.range).length > 0 }
            if !intersectsExcluded {
                handler(match)
            }
        }
    }
}
