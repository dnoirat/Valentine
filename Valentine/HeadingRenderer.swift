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
    private final class FoldVisualAnimation {
        var progress: CGFloat
        let startProgress: CGFloat
        let targetProgress: CGFloat
        let startTime: CFTimeInterval
        let duration: CFTimeInterval
        let foldRange: NSRange
        let textColumnLeftX: CGFloat
        let sectionTopY: CGFloat
        let sectionHeight: CGFloat
        let sectionImage: NSImage?
        let belowImage: NSImage?
        var timer: Timer?

        init(
            start: CGFloat,
            target: CGFloat,
            foldRange: NSRange,
            textColumnLeftX: CGFloat,
            sectionTopY: CGFloat,
            sectionHeight: CGFloat,
            sectionImage: NSImage?,
            belowImage: NSImage?,
            duration: CFTimeInterval = 0.45
        ) {
            self.progress = start
            self.startProgress = start
            self.targetProgress = target
            self.startTime = CACurrentMediaTime()
            self.foldRange = foldRange
            self.textColumnLeftX = textColumnLeftX
            self.sectionTopY = sectionTopY
            self.sectionHeight = sectionHeight
            self.sectionImage = sectionImage
            self.belowImage = belowImage
            self.duration = duration
        }
    }

    private final class BadgeOpacityState {
        var alpha: CGFloat
        var targetAlpha: CGFloat
        var startAlpha: CGFloat
        var startTime: CFTimeInterval
        var duration: CFTimeInterval

        init(alpha: CGFloat, target: CGFloat, duration: CFTimeInterval = 0.24) {
            self.alpha = alpha
            self.targetAlpha = target
            self.startAlpha = alpha
            self.startTime = CACurrentMediaTime()
            self.duration = duration
        }
    }

    /// Mémorise l'offset de début de ligne des titres repliés par instance de NSTextView.
    private static var collapsedHeadingOffsets: [ObjectIdentifier: Set<Int>] = [:]
    /// Animations purement visuelles actives (rotation du triangle + déploiement/repliement par snapshot).
    private static var visualAnimations: [ObjectIdentifier: [Int: FoldVisualAnimation]] = [:]
    /// État d'opacité des triangles pour le fondu d'apparition / disparition.
    private static var badgeOpacities: [ObjectIdentifier: [Int: BadgeOpacityState]] = [:]
    /// Timer unique par vue pilotant le fondu des triangles.
    private static var badgeOpacityTimers: [ObjectIdentifier: Timer] = [:]
    /// Empêche drawBadges de graver les triangles dans les captures d'écran de texte.
    private static var isCapturingSnapshot = false

    static func isHeadingCollapsed(at lineLocation: Int, in textView: NSTextView) -> Bool {
        let id = ObjectIdentifier(textView)
        return collapsedHeadingOffsets[id]?.contains(lineLocation) ?? false
    }

    static func visualProgress(at lineLocation: Int, in textView: NSTextView) -> CGFloat {
        let id = ObjectIdentifier(textView)
        if let anim = visualAnimations[id]?[lineLocation] {
            return anim.progress
        }
        return (collapsedHeadingOffsets[id]?.contains(lineLocation) ?? false) ? 0.0 : 1.0
    }

    static func clearCollapsedState(in textView: NSTextView) {
        let id = ObjectIdentifier(textView)
        visualAnimations[id]?.values.forEach { $0.timer?.invalidate() }
        visualAnimations.removeValue(forKey: id)
        collapsedHeadingOffsets.removeValue(forKey: id)
        badgeOpacityTimers[id]?.invalidate()
        badgeOpacityTimers.removeValue(forKey: id)
        badgeOpacities.removeValue(forKey: id)
    }

    /// Met à jour les offsets repliés lorsqu'une édition décale le texte avant/après.
    static func adjustCollapsedOffsets(in textView: NSTextView, editedRange: NSRange, changeInLength delta: Int) {
        let id = ObjectIdentifier(textView)

        if let offsets = collapsedHeadingOffsets[id], !offsets.isEmpty {
            var updated = Set<Int>()
            for loc in offsets {
                if NSLocationInRange(loc, editedRange) {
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

        if let anims = visualAnimations[id], !anims.isEmpty {
            var updatedAnims: [Int: FoldVisualAnimation] = [:]
            for (loc, state) in anims {
                if NSLocationInRange(loc, editedRange) {
                    state.timer?.invalidate()
                } else if loc >= editedRange.location {
                    let shifted = loc + delta
                    if shifted >= 0 { updatedAnims[shifted] = state }
                } else {
                    updatedAnims[loc] = state
                }
            }
            visualAnimations[id] = updatedAnims
        }

        if let opacities = badgeOpacities[id], !opacities.isEmpty {
            var updatedOpacities: [Int: BadgeOpacityState] = [:]
            for (loc, state) in opacities {
                if NSLocationInRange(loc, editedRange) {
                    continue
                } else if loc >= editedRange.location {
                    let shifted = loc + delta
                    if shifted >= 0 { updatedOpacities[shifted] = state }
                } else {
                    updatedOpacities[loc] = state
                }
            }
            badgeOpacities[id] = updatedOpacities
        }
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
                intersects = selection.location >= foldRange.location && selection.location < NSMaxRange(foldRange)
            } else {
                intersects = NSIntersectionRange(selection, foldRange).length > 0
            }

            if intersects {
                toUnfold.insert(item.lineRange.location)
            }
        }

        guard !toUnfold.isEmpty else { return false }
        for loc in toUnfold {
            visualAnimations[id]?[loc]?.timer?.invalidate()
            visualAnimations[id]?.removeValue(forKey: loc)
        }
        collapsedHeadingOffsets[id]?.subtract(toUnfold)
        return true
    }

    /// Étend une sélection non vide pour englober l'intégralité des sections de titres repliés qu'elle touche.
    static func expandedSelectionRange(for selection: NSRange, in textView: NSTextView) -> NSRange {
        guard selection.length > 0,
              let textStorage = textView.textStorage else {
            return selection
        }

        let id = ObjectIdentifier(textView)
        guard let offsets = collapsedHeadingOffsets[id], !offsets.isEmpty else {
            return selection
        }

        let nsText = textStorage.string as NSString
        guard nsText.length > 0 else { return selection }

        let allHeadings = scanHeadings(in: nsText)
        var effectiveStart = selection.location
        var effectiveEnd = NSMaxRange(selection)

        for (index, item) in allHeadings.enumerated() where offsets.contains(item.lineRange.location) {
            let sectionEnd = fullSectionEnd(forHeadingAt: index, in: allHeadings, textLength: nsText.length)
            let headingSectionRange = NSRange(
                location: item.lineRange.location,
                length: max(item.fullLineRange.length, sectionEnd - item.lineRange.location)
            )

            // Si la sélection touche la ligne du titre replié (ou son contenu masqué), englober toute la section
            if NSIntersectionRange(selection, headingSectionRange).length > 0 {
                effectiveStart = min(effectiveStart, headingSectionRange.location)
                effectiveEnd = max(effectiveEnd, NSMaxRange(headingSectionRange))
            }
        }

        return NSRange(location: effectiveStart, length: max(0, effectiveEnd - effectiveStart))
    }

    /// Si le curseur est placé sur un titre replié (ex. en fin de ligne), redirige l'insertion après toute la section repliée.
    static func adjustedPasteLocation(for selection: NSRange, in textView: NSTextView) -> Int {
        guard let textStorage = textView.textStorage else { return selection.location }
        let id = ObjectIdentifier(textView)
        guard let offsets = collapsedHeadingOffsets[id], !offsets.isEmpty else {
            return selection.location
        }

        let nsText = textStorage.string as NSString
        guard nsText.length > 0 else { return selection.location }

        let allHeadings = scanHeadings(in: nsText)
        for (index, item) in allHeadings.enumerated() where offsets.contains(item.lineRange.location) {
            let sectionEnd = fullSectionEnd(forHeadingAt: index, in: allHeadings, textLength: nsText.length)
            // Curseur au milieu ou à la fin de la ligne du titre replié -> coller après le bloc replié complet
            if selection.location > item.lineRange.location && selection.location <= sectionEnd {
                return sectionEnd
            }
        }
        return selection.location
    }

    private static func fullSectionEnd(forHeadingAt idx: Int, in headings: [ScannedHeading], textLength: Int) -> Int {
        guard idx >= 0, idx < headings.count else { return textLength }
        let current = headings[idx]
        if idx + 1 < headings.count {
            for nextIdx in (idx + 1)..<headings.count {
                if headings[nextIdx].level <= current.level {
                    return headings[nextIdx].lineRange.location
                }
            }
        }
        return textLength
    }

    // MARK: - Animation de fondu des badges

    private static func badgeAlpha(
        for lineLoc: Int,
        shouldShow: Bool,
        in textView: NSTextView
    ) -> CGFloat {
        let id = ObjectIdentifier(textView)
        let target: CGFloat = shouldShow ? 1.0 : 0.0
        var map = badgeOpacities[id] ?? [:]

        if let state = map[lineLoc] {
            if state.targetAlpha != target {
                state.startAlpha = state.alpha
                state.targetAlpha = target
                state.startTime = CACurrentMediaTime()
                state.duration = shouldShow ? 0.14 : 0.24
                startBadgeOpacityTimerIfNeeded(for: textView)
            }
            return state.alpha
        } else {
            let initial: CGFloat = shouldShow ? 1.0 : 0.0
            map[lineLoc] = BadgeOpacityState(
                alpha: initial,
                target: target,
                duration: shouldShow ? 0.14 : 0.24
            )
            badgeOpacities[id] = map
            return initial
        }
    }

    private static func startBadgeOpacityTimerIfNeeded(for textView: NSTextView) {
        let id = ObjectIdentifier(textView)
        guard badgeOpacityTimers[id] == nil else { return }

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak textView] timer in
            guard let textView else {
                timer.invalidate()
                badgeOpacityTimers.removeValue(forKey: id)
                return
            }
            guard var map = badgeOpacities[id] else {
                timer.invalidate()
                badgeOpacityTimers.removeValue(forKey: id)
                return
            }

            let now = CACurrentMediaTime()
            var anyActive = false

            for (loc, state) in map {
                guard state.alpha != state.targetAlpha else { continue }
                let elapsed = now - state.startTime
                let rawT = min(1.0, max(0.0, elapsed / state.duration))
                // Courbe douce à la disparition / apparition (ease-out cubique)
                let easedT: CGFloat = 1.0 - pow(1.0 - rawT, 3.0)
                state.alpha = state.startAlpha + (state.targetAlpha - state.startAlpha) * easedT

                if rawT >= 1.0 {
                    state.alpha = state.targetAlpha
                } else {
                    anyActive = true
                }
                map[loc] = state
            }

            badgeOpacities[id] = map
            textView.needsDisplay = true

            if !anyActive {
                timer.invalidate()
                badgeOpacityTimers.removeValue(forKey: id)
            }
        }
        badgeOpacityTimers[id] = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    // MARK: - Géométrie cliquable

    /// Retourne le rectangle cliquable du triangle d'un titre donné.
    static func badgeRect(
        for heading: ValentineRenderedHeading,
        attributeRange: NSRange? = nil,
        in textView: NSTextView
    ) -> NSRect? {
        guard let layoutManager = textView.layoutManager,
              let textStorage = textView.textStorage else { return nil }

        let nsString = textStorage.string as NSString
        guard nsString.length > 0 else { return nil }

        let anchorLocation = (attributeRange ?? heading.lineRange).location
        let clampedLocation = min(max(0, anchorLocation), nsString.length - 1)
        let liveLineRange = nsString.lineRange(for: NSRange(location: clampedLocation, length: 0))
        guard liveLineRange.length > 0 else { return nil }

        let glyphRange = layoutManager.glyphRange(forCharacterRange: liveLineRange, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return nil }

        var firstUsedRect: NSRect?
        layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { _, usedRect, _, _, stop in
            firstUsedRect = usedRect
            stop.pointee = true
        }
        guard let usedRect = firstUsedRect else { return nil }

        let origin = textView.textContainerOrigin
        let linePadding = textView.textContainer?.lineFragmentPadding ?? 5
        let textLeftX = origin.x + linePadding
        let snapshot = ValentineTypographySettings.shared.snapshot
        let titleFont = headingFont(for: heading.level, snapshot: snapshot)

        let badgeHeight: CGFloat = 28
        let badgeWidth: CGFloat = 32
        let marginGap: CGFloat = 10

        let baselineY = usedRect.maxY + origin.y + titleFont.descender
        let opticalCenterY = baselineY - (titleFont.capHeight * 0.48)

        return NSRect(
            x: floor(textLeftX - badgeWidth - marginGap),
            y: round(opticalCenterY - (badgeHeight / 2)),
            width: badgeWidth,
            height: badgeHeight
        )
    }

    /// Retourne le rectangle de la pastille " … " affichée à droite d'un titre replié.
    static func ellipsisRect(
        for heading: ValentineRenderedHeading,
        attributeRange: NSRange,
        in textView: NSTextView,
        layoutManager: NSLayoutManager,
        snapshot: ValentineTypographySnapshot,
        verticalOffset: CGFloat = 0
    ) -> NSRect? {
        let nsString = (textView.textStorage?.string ?? "") as NSString
        guard nsString.length > 0 else { return nil }
        let clampedLoc = min(max(0, attributeRange.location), nsString.length - 1)
        let liveLineRange = nsString.lineRange(for: NSRange(location: clampedLoc, length: 0))

        let glyphRange = layoutManager.glyphRange(forCharacterRange: liveLineRange, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return nil }

        var lastUsedRect: NSRect?
        layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { _, usedRect, _, _, _ in
            lastUsedRect = usedRect
        }
        guard let usedRect = lastUsedRect else { return nil }

        let origin = textView.textContainerOrigin
        let titleFont = headingFont(for: heading.level, snapshot: snapshot)
        let baselineY = usedRect.maxY + origin.y + titleFont.descender
        let pillFont = snapshot.fontFamily.makeFont(size: max(12, round(titleFont.pointSize * 0.45)), weight: .bold)
        let pillLabel = " … " as NSString
        let pillAttrs: [NSAttributedString.Key: Any] = [.font: pillFont]
        let labelSize = pillLabel.size(withAttributes: pillAttrs)
        let pillWidth = ceil(labelSize.width) + 6
        let pillHeight = ceil(labelSize.height) + 2

        return NSRect(
            x: round(usedRect.maxX + origin.x + 8),
            y: round(baselineY - titleFont.capHeight * 0.5 - pillHeight * 0.5 + verticalOffset),
            width: pillWidth,
            height: pillHeight
        )
    }

    /// Vérifie si un point de la vue survole un triangle de titre visible ou une pastille " … " repliée.
    static func headingBadge(at viewPoint: NSPoint, in textView: NSTextView) -> ValentineRenderedHeading? {
        guard let textStorage = textView.textStorage,
              let layoutManager = textView.layoutManager else { return nil }
        let fullRange = NSRange(location: 0, length: textStorage.length)
        guard fullRange.length > 0 else { return nil }

        let id = ObjectIdentifier(textView)
        let activeAnims = visualAnimations[id] ?? [:]
        let selection = textView.selectedRange()
        let nsString = textStorage.string as NSString
        let snapshot = ValentineTypographySettings.shared.snapshot

        var matched: ValentineRenderedHeading?
        textStorage.enumerateAttribute(.valentineHeading, in: fullRange, options: []) { value, attrRange, stop in
            guard let heading = value as? ValentineRenderedHeading else { return }

            let safeAnchor = min(max(0, attrRange.location), max(0, nsString.length - 1))
            let liveLineRange = nsString.lineRange(for: NSRange(location: safeAnchor, length: 0))
            let lineLoc = liveLineRange.location

            // 1. La pastille " … " est toujours cliquable tant que la section est repliée
            let progress = visualProgress(at: lineLoc, in: textView)
            if progress < 0.85,
               let pillRect = ellipsisRect(
                   for: heading,
                   attributeRange: attrRange,
                   in: textView,
                   layoutManager: layoutManager,
                   snapshot: snapshot
               ),
               pillRect.insetBy(dx: -4, dy: -4).contains(viewPoint) {
                matched = heading
                stop.pointee = true
                return
            }

            // 2. Sinon, vérification classique du triangle (visible uniquement sur la ligne active ou en animation)
            guard let rect = Self.badgeRect(for: heading, attributeRange: attrRange, in: textView) else {
                return
            }

            let isCursorOnHeadingLine = NSLocationInRange(selection.location, liveLineRange)
                || (selection.length > 0 && NSIntersectionRange(selection, liveLineRange).length > 0)
                || (selection.location == NSMaxRange(liveLineRange) && selection.location == nsString.length)
            let isAnimating = activeAnims[lineLoc] != nil
                || activeAnims[heading.lineRange.location] != nil

            guard isCursorOnHeadingLine || isAnimating else { return }

            if rect.insetBy(dx: -4, dy: -4).contains(viewPoint) {
                matched = heading
                stop.pointee = true
            }
        }
        return matched
    }

    /// Bascule l'état plié/déplié et prépare la capture graphique Retina sans masquer le titre parent.
    static func toggleHeadingAt(
        point viewPoint: NSPoint,
        in textView: NSTextView,
        applyHighlight: () -> Void
    ) -> Bool {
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
        let startProgress = visualProgress(at: lineLoc, in: textView)
        let willCollapse = !offsets.contains(lineLoc)

        visualAnimations[id]?[lineLoc]?.timer?.invalidate()
        visualAnimations[id]?.removeValue(forKey: lineLoc)

        let visibleViewportHeight = textView.enclosingScrollView?.contentView.bounds.height ?? textView.visibleRect.height
        let captureBuffer = max(visibleViewportHeight * 1.5, 900)

        let origin = textView.textContainerOrigin
        let textColumnLeftX = max(0, origin.x - 2)
        let textColumnWidth = max(1, textView.bounds.width - textColumnLeftX)

        var sectionTopY: CGFloat = 0
        var sectionHeight: CGFloat = 0
        var sectionImage: NSImage?
        var belowImage: NSImage?

        if willCollapse {
            if let headingBounds = verticalBounds(for: heading.lineRange, in: textView),
               let bounds = verticalBounds(for: foldRange, in: textView) {
                let safeTopY = max(bounds.minY, headingBounds.maxY)
                let safeHeight = max(0, bounds.maxY - safeTopY)
                sectionTopY = safeTopY
                sectionHeight = safeHeight

                if safeHeight > 0 {
                    let sectionRect = NSRect(x: textColumnLeftX, y: safeTopY, width: textColumnWidth, height: safeHeight)
                    sectionImage = captureSnapshot(of: sectionRect, in: textView)
                }

                let belowMaxY = min(textView.bounds.maxY, bounds.maxY + captureBuffer)
                if belowMaxY > bounds.maxY {
                    let belowRect = NSRect(x: textColumnLeftX, y: bounds.maxY, width: textColumnWidth, height: belowMaxY - bounds.maxY)
                    belowImage = captureSnapshot(of: belowRect, in: textView)
                }
            }

            let clipView = textView.enclosingScrollView?.contentView
            let savedScrollOrigin = clipView?.bounds.origin

            offsets.insert(lineLoc)
            let sel = textView.selectedRange()
            if sel.location >= foldRange.location && sel.location <= NSMaxRange(foldRange) {
                let endOfTitle = heading.lineRange.location + heading.lineRange.length
                textView.setSelectedRange(NSRange(location: endOfTitle, length: 0))
            }
            collapsedHeadingOffsets[id] = offsets
            applyHighlight()

            ensureLayoutAroundVisibleArea(in: textView, buffer: captureBuffer)

            if let scrollView = textView.enclosingScrollView, let clipView, let savedScrollOrigin {
                let maxScrollY = max(-clipView.contentInsets.top, textView.bounds.height - clipView.bounds.height + clipView.contentInsets.bottom)
                let clampedY = min(max(savedScrollOrigin.y, -clipView.contentInsets.top), maxScrollY)
                clipView.setBoundsOrigin(NSPoint(x: savedScrollOrigin.x, y: clampedY))
                scrollView.reflectScrolledClipView(clipView)
            }
        } else {
            offsets.remove(lineLoc)
            collapsedHeadingOffsets[id] = offsets
            applyHighlight()

            ensureLayoutAroundVisibleArea(in: textView, buffer: captureBuffer)

            if let headingBounds = verticalBounds(for: heading.lineRange, in: textView),
               let bounds = verticalBounds(for: foldRange, in: textView) {
                let safeTopY = max(bounds.minY, headingBounds.maxY)
                let safeHeight = max(0, bounds.maxY - safeTopY)
                sectionTopY = safeTopY
                sectionHeight = safeHeight

                if safeHeight > 0 {
                    let sectionRect = NSRect(x: textColumnLeftX, y: safeTopY, width: textColumnWidth, height: safeHeight)
                    sectionImage = captureSnapshot(of: sectionRect, in: textView)
                }

                let belowMaxY = min(textView.bounds.maxY, bounds.maxY + captureBuffer)
                if belowMaxY > bounds.maxY {
                    let belowRect = NSRect(x: textColumnLeftX, y: bounds.maxY, width: textColumnWidth, height: belowMaxY - bounds.maxY)
                    belowImage = captureSnapshot(of: belowRect, in: textView)
                }
            }
        }

        let targetProgress: CGFloat = willCollapse ? 0.0 : 1.0
        let animState = FoldVisualAnimation(
            start: startProgress,
            target: targetProgress,
            foldRange: foldRange,
            textColumnLeftX: textColumnLeftX,
            sectionTopY: sectionTopY,
            sectionHeight: sectionHeight,
            sectionImage: sectionImage,
            belowImage: belowImage,
            duration: 0.45
        )
        var viewAnims = visualAnimations[id] ?? [:]
        viewAnims[lineLoc] = animState
        visualAnimations[id] = viewAnims

        let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak textView] timer in
            guard let textView else {
                timer.invalidate()
                return
            }
            let elapsed = CACurrentMediaTime() - animState.startTime
            let rawT = min(1.0, max(0.0, elapsed / animState.duration))
            let easedT: CGFloat = 1.0 - pow(1.0 - rawT, 4.0)

            animState.progress = animState.startProgress + (animState.targetProgress - animState.startProgress) * easedT

            if rawT >= 1.0 {
                animState.progress = animState.targetProgress
                timer.invalidate()
                visualAnimations[id]?.removeValue(forKey: lineLoc)
            }

            textView.needsDisplay = true
        }
        animState.timer = timer
        RunLoop.main.add(timer, forMode: .common)

        return true
    }

    private static func ensureLayoutAroundVisibleArea(in textView: NSTextView, buffer: CGFloat) {
        guard let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer else { return }
        let origin = textView.textContainerOrigin
        let visibleMaxY = textView.visibleRect.maxY - origin.y + buffer
        let targetRect = NSRect(x: 0, y: 0, width: textContainer.size.width, height: max(400, visibleMaxY))
        layoutManager.ensureLayout(forBoundingRect: targetRect, in: textContainer)
    }

    private static func verticalBounds(for charRange: NSRange, in textView: NSTextView) -> (minY: CGFloat, maxY: CGFloat, height: CGFloat)? {
        guard let layoutManager = textView.layoutManager,
              let textStorage = textView.textStorage else { return nil }
        let safeRange = NSIntersectionRange(charRange, NSRange(location: 0, length: textStorage.length))
        guard safeRange.length > 0 else { return nil }

        let glyphRange = layoutManager.glyphRange(forCharacterRange: safeRange, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return nil }

        let originY = textView.textContainerOrigin.y
        var minY = CGFloat.greatestFiniteMagnitude
        var maxY = -CGFloat.greatestFiniteMagnitude

        layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, _, _ in
            let top = lineRect.minY + originY
            let bottom = lineRect.maxY + originY
            if top < minY { minY = top }
            if bottom > maxY { maxY = bottom }
        }

        guard minY < maxY else { return nil }
        return (minY: minY, maxY: maxY, height: maxY - minY)
    }

    private static func captureSnapshot(of rect: NSRect, in textView: NSTextView) -> NSImage? {
        let clampedRect = rect.intersection(textView.bounds)
        guard clampedRect.width >= 1, clampedRect.height >= 1,
              let rep = textView.bitmapImageRepForCachingDisplay(in: clampedRect) else {
            return nil
        }

        isCapturingSnapshot = true
        textView.cacheDisplay(in: clampedRect, to: rep)
        isCapturingSnapshot = false

        let image = NSImage(size: clampedRect.size)
        image.addRepresentation(rep)
        return image
    }

    // MARK: - Calcul des sections hiérarchiques

    struct ScannedHeading {
        let level: Int
        let lineRange: NSRange
        let fullLineRange: NSRange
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

    static func foldableContentRange(forHeadingAt idx: Int, in headings: [ScannedHeading], textLength: Int) -> NSRange {
        guard idx >= 0, idx < headings.count else { return NSRange(location: 0, length: 0) }
        let current = headings[idx]
        let contentStart = NSMaxRange(current.fullLineRange)

        var contentEnd = textLength
        if idx + 1 < headings.count {
            for nextIdx in (idx + 1)..<headings.count {
                if headings[nextIdx].level <= current.level {
                    contentEnd = headings[nextIdx].lineRange.location
                    break
                }
            }
        }

        if contentEnd > contentStart && contentEnd < textLength {
            contentEnd -= 1
        }

        guard contentEnd > contentStart else { return NSRange(location: contentStart, length: 0) }
        return NSRange(location: contentStart, length: contentEnd - contentStart)
    }

    // MARK: - Rendu graphique

    static func headingFont(for level: Int, snapshot: ValentineTypographySnapshot) -> NSFont {
        snapshot.headingFont(forLevel: level)
    }

    static func drawBadges(in textView: NSTextView, dirtyRect: NSRect) {
        guard !isCapturingSnapshot else { return }

        guard let textStorage = textView.textStorage,
              let layoutManager = textView.layoutManager else {
            return
        }

        let fullRange = NSRange(location: 0, length: textStorage.length)
        guard fullRange.length > 0 else { return }

        if let textContainer = textView.textContainer {
            let origin = textView.textContainerOrigin
            let visibleBottomY = max(dirtyRect.maxY, textView.visibleRect.maxY) - origin.y + 120
            let layoutRect = NSRect(x: 0, y: 0, width: textContainer.size.width, height: max(200, visibleBottomY))
            layoutManager.ensureLayout(forBoundingRect: layoutRect, in: textContainer)
        }

        let id = ObjectIdentifier(textView)
        let activeAnims = visualAnimations[id] ?? [:]
        let snapshot = ValentineTypographySettings.shared.snapshot
        let selection = textView.selectedRange()
        let nsString = textStorage.string as NSString

        textView.effectiveAppearance.performAsCurrentDrawingAppearance {
            textStorage.enumerateAttribute(.valentineHeading, in: fullRange, options: []) { value, attrRange, _ in
                guard let heading = value as? ValentineRenderedHeading,
                      var badgeRect = Self.badgeRect(for: heading, attributeRange: attrRange, in: textView) else {
                    return
                }
                let headingColor = ValentinePalette.headingNS(for: heading.level)

                var verticalOffset: CGFloat = 0
                var isClippedByUnfoldingParent = false

                for (animHeadingLoc, anim) in activeAnims where heading.lineRange.location > animHeadingLoc && anim.sectionHeight > 0 {
                    if NSLocationInRange(heading.lineRange.location, anim.foldRange) {
                        let startY = anim.sectionTopY - (badgeRect.height * 0.5)
                        let currentBadgeY = startY + (badgeRect.origin.y - startY) * anim.progress
                        verticalOffset += currentBadgeY - badgeRect.origin.y

                        let revealBottomY = anim.sectionTopY + (anim.sectionHeight * anim.progress)
                        if badgeRect.origin.y + verticalOffset + (badgeRect.height * 0.5) > revealBottomY {
                            isClippedByUnfoldingParent = true
                        }
                    } else if heading.lineRange.location >= NSMaxRange(anim.foldRange) {
                        if anim.targetProgress < 0.5 {
                            verticalOffset += anim.sectionHeight * anim.progress
                        } else {
                            verticalOffset -= anim.sectionHeight * (1.0 - anim.progress)
                        }
                    }
                }

                guard !isClippedByUnfoldingParent else { return }
                badgeRect.origin.y += verticalOffset

                let safeAnchor = min(max(0, attrRange.location), max(0, nsString.length - 1))
                let liveLineRange = nsString.lineRange(for: NSRange(location: safeAnchor, length: 0))
                let lineLoc = liveLineRange.location

                let progress = visualProgress(at: lineLoc, in: textView)
                let isAnimating = activeAnims[lineLoc] != nil
                    || activeAnims[heading.lineRange.location] != nil

                let isCursorOnHeadingLine = NSLocationInRange(selection.location, liveLineRange)
                    || (selection.length > 0 && NSIntersectionRange(selection, liveLineRange).length > 0)
                    || (selection.location == NSMaxRange(liveLineRange) && selection.location == nsString.length)

                let shouldShow = isCursorOnHeadingLine || isAnimating
                let visibilityAlpha = badgeAlpha(for: lineLoc, shouldShow: shouldShow, in: textView)

                if visibilityAlpha > 0.01,
                   badgeRect.insetBy(dx: -4, dy: -4).intersects(dirtyRect) {
                    drawTriangleBadge(
                        in: badgeRect,
                        level: heading.level,
                        foldProgress: progress,
                        hasContent: heading.hasFoldableContent,
                        snapshot: snapshot,
                        fillColor: headingColor,
                        visibilityAlpha: visibilityAlpha
                    )
                }

                if progress < 0.85 {
                    let pillAlpha = min(1.0, (0.85 - progress) / 0.55)
                    drawCollapsedEllipsis(
                        for: heading,
                        attributeRange: attrRange,
                        in: textView,
                        layoutManager: layoutManager,
                        snapshot: snapshot,
                        color: headingColor,
                        alpha: pillAlpha,
                        verticalOffset: verticalOffset,
                        dirtyRect: dirtyRect
                    )
                }
            }
        }
    }

    static func drawRevealOverlays(in textView: NSTextView, dirtyRect: NSRect) {
        let id = ObjectIdentifier(textView)
        guard let anims = visualAnimations[id], !anims.isEmpty else { return }

        let bgColor = ValentineTypographySettings.shared.snapshot.backgroundColor

        for (_, anim) in anims where anim.sectionHeight > 0 {
            let currentHeight = anim.sectionHeight * anim.progress
            let colWidth = max(1, textView.bounds.width - anim.textColumnLeftX)
            let coverMaxY = max(anim.sectionTopY + anim.sectionHeight, textView.visibleRect.maxY)
            let coverRect = NSRect(
                x: anim.textColumnLeftX,
                y: anim.sectionTopY,
                width: colWidth,
                height: max(0, coverMaxY - anim.sectionTopY)
            )

            guard coverRect.intersects(dirtyRect) else { continue }

            bgColor.setFill()
            coverRect.fill()

            if let sectionImg = anim.sectionImage, currentHeight > 0.5 {
                let destRect = NSRect(
                    x: anim.textColumnLeftX,
                    y: anim.sectionTopY,
                    width: sectionImg.size.width,
                    height: currentHeight
                )
                let srcRect = NSRect(
                    x: 0,
                    y: sectionImg.size.height - currentHeight,
                    width: sectionImg.size.width,
                    height: currentHeight
                )
                sectionImg.draw(
                    in: destRect,
                    from: srcRect,
                    operation: .sourceOver,
                    fraction: anim.progress,
                    respectFlipped: true,
                    hints: nil
                )
            }

            if let belowImg = anim.belowImage {
                let belowDestRect = NSRect(
                    x: anim.textColumnLeftX,
                    y: anim.sectionTopY + currentHeight,
                    width: belowImg.size.width,
                    height: belowImg.size.height
                )
                belowImg.draw(
                    in: belowDestRect,
                    from: NSRect(origin: .zero, size: belowImg.size),
                    operation: .sourceOver,
                    fraction: 1.0,
                    respectFlipped: true,
                    hints: nil
                )
            }
        }
    }

    private static func drawCollapsedEllipsis(
        for heading: ValentineRenderedHeading,
        attributeRange: NSRange,
        in textView: NSTextView,
        layoutManager: NSLayoutManager,
        snapshot: ValentineTypographySnapshot,
        color: NSColor,
        alpha: CGFloat,
        verticalOffset: CGFloat = 0,
        dirtyRect: NSRect
    ) {
        guard let pillRect = ellipsisRect(
            for: heading,
            attributeRange: attributeRange,
            in: textView,
            layoutManager: layoutManager,
            snapshot: snapshot,
            verticalOffset: verticalOffset
        ),
        pillRect.insetBy(dx: -2, dy: -2).intersects(dirtyRect) else { return }

        let titleFont = headingFont(for: heading.level, snapshot: snapshot)
        let pillFont = snapshot.fontFamily.makeFont(size: max(12, round(titleFont.pointSize * 0.45)), weight: .bold)
        let pillLabel = " … " as NSString
        let pillAttrs: [NSAttributedString.Key: Any] = [
            .font: pillFont,
            .foregroundColor: color.withAlphaComponent(0.90 * alpha)
        ]

        let path = NSBezierPath(roundedRect: pillRect, xRadius: 5, yRadius: 5)
        color.withAlphaComponent(0.14 * alpha).setFill()
        path.fill()

        pillLabel.draw(
            at: NSPoint(x: pillRect.minX + 3, y: pillRect.minY + 1),
            withAttributes: pillAttrs
        )
    }

    private static func drawTriangleBadge(
        in rect: NSRect,
        level: Int,
        foldProgress: CGFloat,
        hasContent: Bool,
        snapshot: ValentineTypographySnapshot,
        fillColor: NSColor,
        visibilityAlpha: CGFloat = 1.0
    ) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()

        let p1 = CGPoint(x: rect.minX + 1, y: rect.minY + 2)
        let p2 = CGPoint(x: rect.maxX - 1, y: rect.minY + 2)
        let p3 = CGPoint(x: rect.midX, y: rect.maxY - 1)

        let angle = -(1.0 - foldProgress) * (.pi / 2.0)
        let center = CGPoint(x: rect.midX, y: rect.midY)

        var transform = CGAffineTransform.identity
        transform = transform.translatedBy(x: center.x, y: center.y)
        transform = transform.rotated(by: angle)
        transform = transform.translatedBy(x: -center.x, y: -center.y)

        let rp1 = p1.applying(transform)
        let rp2 = p2.applying(transform)
        let rp3 = p3.applying(transform)

        let trianglePath = roundedTrianglePath(p1: rp1, p2: rp2, p3: rp3, cornerRadius: 2.4)

        let baseAlpha: CGFloat = level <= 2 ? 0.90 : (level <= 4 ? 0.82 : 0.74)
        let alpha: CGFloat = (hasContent ? baseAlpha : baseAlpha * 0.45) * visibilityAlpha
        ctx.setFillColor(fillColor.withAlphaComponent(alpha).cgColor)
        ctx.addPath(trianglePath)
        ctx.fillPath()

        let numeralFont = snapshot.fontFamily.makeFont(size: 13.5, weight: .bold)
        let numeralStr = "\(level)" as NSString
        let numeralAttrs: [NSAttributedString.Key: Any] = [
            .font: numeralFont,
            .foregroundColor: snapshot.backgroundColor.withAlphaComponent(visibilityAlpha)
        ]
        let strSize = numeralStr.size(withAttributes: numeralAttrs)

        let openCenter = CGPoint(x: rect.midX, y: rect.minY + (rect.height * 0.39))
        let closedCenter = CGPoint(x: rect.minX + (rect.width * 0.38), y: rect.midY)
        let opticalCenterX = closedCenter.x + (openCenter.x - closedCenter.x) * foldProgress
        let opticalCenterY = closedCenter.y + (openCenter.y - closedCenter.y) * foldProgress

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
