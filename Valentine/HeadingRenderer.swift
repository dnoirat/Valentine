import AppKit

extension NSAttributedString.Key {
    static let valentineHeading = NSAttributedString.Key("ValentineHeading")
    static let valentineFolded = NSAttributedString.Key("ValentineFolded")
}

struct ValentineRenderedHeading: Equatable {
    let level: Int
    let lineRange: NSRange
    let markerRange: NSRange
    var isCollapsed: Bool = false
    var hasFoldableContent: Bool = true
}

enum HeadingRenderer {
    /// Mémorise l'offset de début de ligne des titres repliés par instance de NSTextView.
    private static var collapsedHeadingOffsets: [ObjectIdentifier: Set<Int>] = [:]

    static func isHeadingCollapsed(at lineLocation: Int, in textView: NSTextView) -> Bool {
        let id = ObjectIdentifier(textView)
        return collapsedHeadingOffsets[id]?.contains(lineLocation) ?? false
    }

    static func clearCollapsedState(in textView: NSTextView) {
        collapsedHeadingOffsets.removeValue(forKey: ObjectIdentifier(textView))
    }

    /// Met à jour les offsets repliés lorsqu'une édition décale le texte avant/après.
    static func adjustCollapsedOffsets(in textView: NSTextView, editedRange: NSRange, changeInLength delta: Int) {
        let id = ObjectIdentifier(textView)
        guard let offsets = collapsedHeadingOffsets[id], !offsets.isEmpty else { return }

        var updated = Set<Int>()
        for loc in offsets {
            if NSLocationInRange(loc, editedRange) {
                // La ligne du titre elle-même a été modifiée
                continue
            } else if loc >= editedRange.location {
                let shifted = loc + delta
                if shifted >= 0 { updated.insert(shifted) }
            } else {
                updated.insert(loc)
            }
        }
        collapsedHeadingOffsets[id] = updated
    }

    /// Déplie automatiquement toute section contenant le curseur ou la sélection.
    static func unfoldSectionsContaining(_ selection: NSRange, in textView: NSTextView) -> Bool {
        let id = ObjectIdentifier(textView)
        guard let offsets = collapsedHeadingOffsets[id], !offsets.isEmpty,
              let textStorage = textView.textStorage else {
            return false
        }

        let nsText = textStorage.string as NSString
        guard nsText.length > 0 else { return false }

        let allHeadings = scanHeadings(in: nsText)
        var toUnfold = Set<Int>()

        for (index, item) in allHeadings.enumerated() where offsets.contains(item.lineRange.location) {
            let foldRange = foldableContentRange(forHeadingAt: index, in: allHeadings, textLength: nsText.length)
            guard foldRange.length > 0 else { continue }

            let intersects: Bool
            if selection.length == 0 {
                intersects = selection.location > foldRange.location && selection.location < NSMaxRange(foldRange)
            } else {
                intersects = NSIntersectionRange(selection, foldRange).length > 0
            }

            if intersects {
                toUnfold.insert(item.lineRange.location)
            }
        }

        guard !toUnfold.isEmpty else { return false }
        collapsedHeadingOffsets[id]?.subtract(toUnfold)
        return true
    }

    /// Retourne le rectangle cliquable du triangle d'un titre donné.
    static func badgeRect(for heading: ValentineRenderedHeading, in textView: NSTextView) -> NSRect? {
        guard let layoutManager = textView.layoutManager else { return nil }

        let glyphRange = layoutManager.glyphRange(forCharacterRange: heading.lineRange, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return nil }

        var firstLineRect: NSRect?
        var firstGlyphIndex: Int?
        layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, lineGlyphRange, stop in
            firstLineRect = lineRect
            firstGlyphIndex = lineGlyphRange.location
            stop.pointee = true
        }
        guard let lineRect = firstLineRect, let glyphIdx = firstGlyphIndex else { return nil }

        let origin = textView.textContainerOrigin
        let linePadding = textView.textContainer?.lineFragmentPadding ?? 5
        let textLeftX = origin.x + linePadding
        let snapshot = ValentineTypographySettings.shared.snapshot
        let titleFont = headingFont(for: heading.level, snapshot: snapshot)

        // Taille harmonisée sur le niveau 3 (28 pt) pour tous les titres H1..H6
        let badgeHeight: CGFloat = 28
        let badgeWidth: CGFloat = 32
        let marginGap: CGFloat = 10

        let baselineOffset = layoutManager.typesetter.baselineOffset(
            in: layoutManager,
            glyphIndex: glyphIdx
        )
        let baselineY = lineRect.maxY + origin.y - baselineOffset
        let capCenterY = baselineY - (titleFont.capHeight / 2)

        return NSRect(
            x: floor(textLeftX - badgeWidth - marginGap),
            y: round(capCenterY - (badgeHeight / 2)),
            width: badgeWidth,
            height: badgeHeight
        )
    }

    /// Vérifie si un point de la vue survole un triangle de titre.
    static func headingBadge(at viewPoint: NSPoint, in textView: NSTextView) -> ValentineRenderedHeading? {
        guard let textStorage = textView.textStorage else { return nil }
        let fullRange = NSRange(location: 0, length: textStorage.length)
        guard fullRange.length > 0 else { return nil }

        var matched: ValentineRenderedHeading?
        textStorage.enumerateAttribute(.valentineHeading, in: fullRange, options: []) { value, _, stop in
            guard let heading = value as? ValentineRenderedHeading,
                  let rect = badgeRect(for: heading, in: textView) else {
                return
            }
            if rect.insetBy(dx: -4, dy: -4).contains(viewPoint) {
                matched = heading
                stop.pointee = true
            }
        }
        return matched
    }

    /// Bascule l'état plié/déplié du titre situé sous `viewPoint`. Retourne `true` si un titre pliable a été cliqué.
    static func toggleHeadingAt(point viewPoint: NSPoint, in textView: NSTextView) -> Bool {
        guard let heading = headingBadge(at: viewPoint, in: textView),
              let textStorage = textView.textStorage else {
            return false
        }

        let nsText = textStorage.string as NSString
        let allHeadings = scanHeadings(in: nsText)
        guard let index = allHeadings.firstIndex(where: { $0.lineRange.location == heading.lineRange.location }) else {
            return false
        }

        let foldRange = foldableContentRange(forHeadingAt: index, in: allHeadings, textLength: nsText.length)
        guard foldRange.length > 0 else { return false }

        let id = ObjectIdentifier(textView)
        var offsets = collapsedHeadingOffsets[id] ?? []
        let lineLoc = heading.lineRange.location

        if offsets.contains(lineLoc) {
            offsets.remove(lineLoc)
        } else {
            offsets.insert(lineLoc)
            // Si le curseur se trouvait dans la zone qu'on replie, on le ramène à la fin du titre
            let sel = textView.selectedRange()
            if sel.location > foldRange.location && sel.location <= NSMaxRange(foldRange) {
                let endOfTitle = heading.lineRange.location + heading.lineRange.length
                textView.setSelectedRange(NSRange(location: endOfTitle, length: 0))
            }
        }
        collapsedHeadingOffsets[id] = offsets
        return true
    }

    // MARK: - Calcul des sections hiérarchiques

    struct ScannedHeading {
        let level: Int
        let lineRange: NSRange      // Sans le \n final
        let fullLineRange: NSRange  // Avec le \n final
    }

    private static let headingScanRegex = try! NSRegularExpression(pattern: #"^(#{1,6})([ \t]+)(.*)$"#)

    static func scanHeadings(in nsText: NSString) -> [ScannedHeading] {
        guard nsText.length > 0 else { return [] }
        let codeBlocks = CodeBlockRenderer.findCodeBlockRanges(in: nsText as String)
        var results: [ScannedHeading] = []

        var pos = 0
        while pos < nsText.length {
            let fullLineRange = nsText.lineRange(for: NSRange(location: pos, length: 0))
            let rawLine = nsText.substring(with: fullLineRange)
            let cleanLine = rawLine.trimmingCharacters(in: .newlines)
            let lineRange = NSRange(location: fullLineRange.location, length: (cleanLine as NSString).length)

            let insideCode = codeBlocks.contains { NSIntersectionRange($0, fullLineRange).length > 0 }
            if !insideCode,
               let match = headingScanRegex.firstMatch(in: cleanLine, range: NSRange(location: 0, length: lineRange.length)) {
                let level = match.range(at: 1).length
                results.append(ScannedHeading(level: level, lineRange: lineRange, fullLineRange: fullLineRange))
            }

            pos = NSMaxRange(fullLineRange)
        }
        return results
    }

    /// Plage de caractères appartenant à la section du titre d'index `idx` (du \n de fin de titre jusqu'au prochain titre <= level).
    static func foldableContentRange(forHeadingAt idx: Int, in headings: [ScannedHeading], textLength: Int) -> NSRange {
        guard idx >= 0, idx < headings.count else { return NSRange(location: 0, length: 0) }
        let current = headings[idx]
        let contentStart = NSMaxRange(current.lineRange) // Inclut le \n de la ligne du titre

        var contentEnd = textLength
        if idx + 1 < headings.count {
            for nextIdx in (idx + 1)..<headings.count {
                if headings[nextIdx].level <= current.level {
                    contentEnd = headings[nextIdx].lineRange.location
                    break
                }
            }
        }

        // Retirer l'éventuel saut de ligne juste avant le titre suivant pour conserver la séparation propre
        if contentEnd > contentStart && contentEnd < textLength {
            contentEnd -= 1
        }

        guard contentEnd > contentStart else { return NSRange(location: contentStart, length: 0) }
        return NSRange(location: contentStart, length: contentEnd - contentStart)
    }

    // MARK: - Rendu graphique

    private static func headingFont(for level: Int, snapshot: ValentineTypographySnapshot) -> NSFont {
        let sizes: [Int: CGFloat] = [
            1: 40,
            2: 32,
            3: 28,
            4: 24,
            5: 20,
            6: 18
        ]
        let size = sizes[level] ?? snapshot.fontSize
        let weight: NSFont.Weight = level >= 5 ? .regular : .bold
        return snapshot.fontFamily.makeFont(size: size, weight: weight)
    }

    /// Dessine dans la marge gauche un triangle plein aux angles adoucis (▼ déplié par défaut / ▶ replié)
    /// harmonisé sur la taille du niveau 3 (28 pt), contenant le chiffre du niveau (1..6) en réserve.
    static func drawBadges(in textView: NSTextView, dirtyRect: NSRect) {
        guard let textStorage = textView.textStorage,
              let layoutManager = textView.layoutManager else {
            return
        }

        let fullRange = NSRange(location: 0, length: textStorage.length)
        guard fullRange.length > 0 else { return }

        let snapshot = ValentineTypographySettings.shared.snapshot
        let fillColor = snapshot.usesThemedAccents ? snapshot.accentColor : snapshot.syntaxColor

        textView.effectiveAppearance.performAsCurrentDrawingAppearance {
            textStorage.enumerateAttribute(.valentineHeading, in: fullRange, options: []) { value, _, _ in
                guard let heading = value as? ValentineRenderedHeading,
                      let badgeRect = badgeRect(for: heading, in: textView) else {
                    return
                }

                if badgeRect.insetBy(dx: -4, dy: -4).intersects(dirtyRect) {
                    drawTriangleBadge(
                        in: badgeRect,
                        level: heading.level,
                        isCollapsed: heading.isCollapsed,
                        hasContent: heading.hasFoldableContent,
                        snapshot: snapshot,
                        fillColor: fillColor
                    )
                }

                // Si le titre est replié, afficher un discret indicateur « … » en fin de ligne
                if heading.isCollapsed {
                    drawCollapsedEllipsis(
                        for: heading,
                        in: textView,
                        layoutManager: layoutManager,
                        snapshot: snapshot,
                        color: fillColor,
                        dirtyRect: dirtyRect
                    )
                }
            }
        }
    }

    private static func drawCollapsedEllipsis(
        for heading: ValentineRenderedHeading,
        in textView: NSTextView,
        layoutManager: NSLayoutManager,
        snapshot: ValentineTypographySnapshot,
        color: NSColor,
        dirtyRect: NSRect
    ) {
        let glyphRange = layoutManager.glyphRange(forCharacterRange: heading.lineRange, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return }

        var lastLineRect: NSRect?
        var lastUsedRect: NSRect?
        var lastGlyphIndex: Int?
        layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, usedRect, _, lineGlyphRange, _ in
            lastLineRect = lineRect
            lastUsedRect = usedRect
            lastGlyphIndex = lineGlyphRange.location
        }
        guard let lineRect = lastLineRect, let usedRect = lastUsedRect, let glyphIdx = lastGlyphIndex else { return }

        let origin = textView.textContainerOrigin
        let titleFont = headingFont(for: heading.level, snapshot: snapshot)
        let baselineOffset = layoutManager.typesetter.baselineOffset(in: layoutManager, glyphIndex: glyphIdx)
        let baselineY = lineRect.maxY + origin.y - baselineOffset

        let pillFont = snapshot.fontFamily.makeFont(size: max(12, round(titleFont.pointSize * 0.45)), weight: .bold)
        let pillLabel = " … " as NSString
        let pillAttrs: [NSAttributedString.Key: Any] = [
            .font: pillFont,
            .foregroundColor: color.withAlphaComponent(0.90)
        ]
        let labelSize = pillLabel.size(withAttributes: pillAttrs)
        let pillWidth = ceil(labelSize.width) + 6
        let pillHeight = ceil(labelSize.height) + 2

        let pillRect = NSRect(
            x: round(usedRect.maxX + origin.x + 8),
            y: round(baselineY - titleFont.capHeight * 0.5 - pillHeight * 0.5),
            width: pillWidth,
            height: pillHeight
        )

        guard pillRect.insetBy(dx: -2, dy: -2).intersects(dirtyRect) else { return }

        let path = NSBezierPath(roundedRect: pillRect, xRadius: 5, yRadius: 5)
        color.withAlphaComponent(0.14).setFill()
        path.fill()

        pillLabel.draw(
            at: NSPoint(x: pillRect.minX + 3, y: pillRect.minY + 1),
            withAttributes: pillAttrs
        )
    }

    private static func drawTriangleBadge(
        in rect: NSRect,
        level: Int,
        isCollapsed: Bool,
        hasContent: Bool,
        snapshot: ValentineTypographySnapshot,
        fillColor: NSColor
    ) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()

        let p1: CGPoint
        let p2: CGPoint
        let p3: CGPoint

        if isCollapsed {
            // Triangle pointant vers la droite (▶) lorsque la section est repliée
            p1 = CGPoint(x: rect.minX + 1.5, y: rect.minY + 1)
            p2 = CGPoint(x: rect.maxX - 0.5, y: rect.midY)
            p3 = CGPoint(x: rect.minX + 1.5, y: rect.maxY - 1)
        } else {
            // Triangle pointant vers le bas (▼) par défaut lorsque la section est dépliée
            p1 = CGPoint(x: rect.minX + 1, y: rect.minY + 2)
            p2 = CGPoint(x: rect.maxX - 1, y: rect.minY + 2)
            p3 = CGPoint(x: rect.midX, y: rect.maxY - 1)
        }

        let trianglePath = roundedTrianglePath(p1: p1, p2: p2, p3: p3, cornerRadius: 2.4)

        let baseAlpha: CGFloat = level <= 2 ? 0.88 : (level <= 4 ? 0.78 : 0.68)
        let alpha: CGFloat = hasContent ? baseAlpha : baseAlpha * 0.45
        ctx.setFillColor(fillColor.withAlphaComponent(alpha).cgColor)
        ctx.addPath(trianglePath)
        ctx.fillPath()

        let numeralFont = snapshot.fontFamily.makeFont(size: 13.5, weight: .bold)
        let numeralStr = "\(level)" as NSString
        let numeralAttrs: [NSAttributedString.Key: Any] = [
            .font: numeralFont,
            .foregroundColor: snapshot.backgroundColor
        ]
        let strSize = numeralStr.size(withAttributes: numeralAttrs)

        let opticalCenterX: CGFloat
        let opticalCenterY: CGFloat
        if isCollapsed {
            opticalCenterX = rect.minX + (rect.width * 0.38)
            opticalCenterY = rect.midY
        } else {
            opticalCenterX = rect.midX
            opticalCenterY = rect.minY + (rect.height * 0.39)
        }

        let textPoint = NSPoint(
            x: round(opticalCenterX - (strSize.width / 2)),
            y: round(opticalCenterY - (strSize.height / 2))
        )
        numeralStr.draw(at: textPoint, withAttributes: numeralAttrs)

        ctx.restoreGState()
    }

    private static func roundedTrianglePath(
        p1: CGPoint,
        p2: CGPoint,
        p3: CGPoint,
        cornerRadius: CGFloat
    ) -> CGPath {
        let points = [p1, p2, p3]
        let path = CGMutablePath()

        for i in 0..<3 {
            let prev = points[(i + 2) % 3]
            let curr = points[i]
            let next = points[(i + 1) % 3]

            let v1 = CGVector(dx: prev.x - curr.x, dy: prev.y - curr.y)
            let v2 = CGVector(dx: next.x - curr.x, dy: next.y - curr.y)
            let len1 = hypot(v1.dx, v1.dy)
            let len2 = hypot(v2.dx, v2.dy)

            let r = min(cornerRadius, len1 * 0.35, len2 * 0.35)
            let start = CGPoint(x: curr.x + (v1.dx / len1) * r, y: curr.y + (v1.dy / len1) * r)
            let end = CGPoint(x: curr.x + (v2.dx / len2) * r, y: curr.y + (v2.dy / len2) * r)

            if i == 0 {
                path.move(to: start)
            } else {
                path.addLine(to: start)
            }
            path.addQuadCurve(to: end, control: curr)
        }

        path.closeSubpath()
        return path
    }
}
