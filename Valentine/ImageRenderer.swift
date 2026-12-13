import AppKit
import Quartz

extension NSAttributedString.Key {
    static let valentineImage = NSAttributedString.Key("ValentineImage")
}

struct ValentineRenderedImage: Equatable {
    let lineRange: NSRange
    let altTextRange: NSRange
    let pathRange: NSRange
    let altText: String
    let rawPath: String
    let resolvedURL: URL
    let naturalPixelSize: CGSize
    let imageSize: CGSize
    let captionHeight: CGFloat
    let totalBlockHeight: CGFloat

    /// Recalcule immédiatement les dimensions d'affichage lors d'un redimensionnement interactif.
    func withUpdatedDisplayWidth(_ newWidth: CGFloat, maxAllowedWidth: CGFloat) -> ValentineRenderedImage {
        let clampedWidth = floor(min(max(newWidth, ImageRenderer.minDisplayWidth), maxAllowedWidth))
        let aspectRatio = naturalPixelSize.width > 0
            ? (naturalPixelSize.height / naturalPixelSize.width)
            : (imageSize.height / max(1, imageSize.width))
        let clampedHeight = max(24, floor(clampedWidth * aspectRatio))
        let newImageSize = CGSize(width: clampedWidth, height: clampedHeight)
        let newTotalHeight = newImageSize.height + captionHeight + (ImageRenderer.verticalPadding * 2)

        return ValentineRenderedImage(
            lineRange: lineRange,
            altTextRange: altTextRange,
            pathRange: pathRange,
            altText: altText,
            rawPath: rawPath,
            resolvedURL: resolvedURL,
            naturalPixelSize: naturalPixelSize,
            imageSize: newImageSize,
            captionHeight: captionHeight,
            totalBlockHeight: newTotalHeight
        )
    }
}

enum ImageRenderer {
    static let cornerRadius: CGFloat = 6
    static let borderWidth: CGFloat = 0.5
    static let verticalPadding: CGFloat = 6
    static let captionSpacing: CGFloat = 6
    static let minDisplayWidth: CGFloat = 120
    static let maxDisplayHeight: CGFloat = 460
    static let handleSize: CGFloat = 24
    static let borderColor = NSColor.labelColor.withAlphaComponent(0.16)
    static let selectionBorderColor = ValentinePalette.olivettiRedNS

    private static let standaloneImageRegex = try! NSRegularExpression(
        pattern: #"^[ \t]*!\[([^\]]*)\]\(([^)\r\n]+)\)[ \t]*\r?$"#,
        options: [.anchorsMatchLines]
    )

    private static var captionFont: NSFont {
        ValentineTypographySettings.shared.snapshot.fontFamily.makeFont(size: 12, weight: .regular, italic: true)
    }

    static func normalizedStoreKey(for rawPath: String) -> String {
        rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Détecte les images Markdown autonomes `![alt](chemin)` dont le fichier image existe sur le disque.
    static func findImages(
        in text: String,
        excluding excludedRanges: [NSRange],
        documentURL: URL?,
        editorColumnWidth: CGFloat,
        onAsyncImageReady: (() -> Void)? = nil
    ) -> [ValentineRenderedImage] {
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        guard fullRange.length > 0 else { return [] }

        var results: [ValentineRenderedImage] = []

        standaloneImageRegex.enumerateMatches(in: text, options: [], range: fullRange) { match, _, _ in
            guard let match else { return }
            let rawLineRange = match.range(at: 0)
            let trimmedLineStr = nsText.substring(with: rawLineRange).trimmingCharacters(in: .newlines)
            let lineRange = NSRange(location: rawLineRange.location, length: (trimmedLineStr as NSString).length)
            guard lineRange.length > 0 else { return }

            let intersectsExcluded = excludedRanges.contains { NSIntersectionRange($0, lineRange).length > 0 }
            guard !intersectsExcluded else { return }

            let altRange = match.range(at: 1)
            let pathRange = match.range(at: 2)
            let altText = nsText.substring(with: altRange).trimmingCharacters(in: .whitespacesAndNewlines)
            let rawPath = normalizedStoreKey(for: nsText.substring(with: pathRange))

            guard let resolvedURL = ValentineImageStore.shared.resolveImageURL(from: rawPath, relativeTo: documentURL),
                  FileManager.default.fileExists(atPath: resolvedURL.path) else {
                return
            }

            guard let pixelDimensions = imageDimensions(at: resolvedURL, onAsyncImageReady: onAsyncImageReady),
                  pixelDimensions.width > 0, pixelDimensions.height > 0 else {
                return
            }

            let maxAllowedWidth = max(minDisplayWidth, editorColumnWidth)
            let displaySize: CGSize

            if let customWidth = ValentineImageStore.shared.customDisplayWidth(for: rawPath) {
                let clampedWidth = min(max(customWidth, minDisplayWidth), maxAllowedWidth)
                let aspectRatio = pixelDimensions.height / pixelDimensions.width
                displaySize = CGSize(
                    width: floor(clampedWidth),
                    height: max(24, floor(clampedWidth * aspectRatio))
                )
            } else {
                let scale = min(1.0, maxAllowedWidth / pixelDimensions.width, maxDisplayHeight / pixelDimensions.height)
                displaySize = CGSize(
                    width: floor(pixelDimensions.width * scale),
                    height: floor(pixelDimensions.height * scale)
                )
            }

            let captionHeight: CGFloat = altText.isEmpty ? 0 : (ceil(captionFont.ascender - captionFont.descender) + captionSpacing)
            let totalBlockHeight = displaySize.height + captionHeight + (verticalPadding * 2)

            results.append(
                ValentineRenderedImage(
                    lineRange: lineRange,
                    altTextRange: altRange,
                    pathRange: pathRange,
                    altText: altText,
                    rawPath: rawPath,
                    resolvedURL: resolvedURL,
                    naturalPixelSize: pixelDimensions,
                    imageSize: displaySize,
                    captionHeight: captionHeight,
                    totalBlockHeight: totalBlockHeight
                )
            )
        }

        return results
    }

    static func makeParagraphStyle(
        for image: ValentineRenderedImage,
        lineSpacing: CGFloat,
        paragraphSpacing: CGFloat = 0
    ) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        style.lineBreakMode = .byWordWrapping
        style.paragraphSpacing = image.totalBlockHeight + paragraphSpacing
        return style
    }

    /// Applique immédiatement la nouvelle taille d'une image dans le textStorage et invalide sa mise en page.
    static func applyUpdatedImage(_ updated: ValentineRenderedImage, in textView: NSTextView) {
        guard let storage = textView.textStorage,
              let layoutManager = textView.layoutManager else {
            return
        }

        let range = NSIntersectionRange(updated.lineRange, NSRange(location: 0, length: storage.length))
        guard range.length > 0 else { return }

        let snapshot = ValentineTypographySettings.shared.snapshot
        let paragraphStyle = makeParagraphStyle(
            for: updated,
            lineSpacing: snapshot.lineSpacing,
            paragraphSpacing: snapshot.paragraphSpacing
        )

        storage.beginEditing()
        storage.addAttributes([
            .valentineImage: updated,
            .paragraphStyle: paragraphStyle
        ], range: range)
        storage.endEditing()

        let invalidationRange = NSRange(location: range.location, length: storage.length - range.location)
        layoutManager.invalidateLayout(forCharacterRange: invalidationRange, actualCharacterRange: nil)
        layoutManager.ensureLayout(forCharacterRange: range)
        layoutManager.invalidateDisplay(forCharacterRange: invalidationRange)
    }

    /// Calcule la coordonnée Y du haut du bloc image (la syntaxe brute de l'image restant masquée en permanence).
    private static func blockTopY(for lineRect: NSRect, originY: CGFloat) -> CGFloat {
        lineRect.minY + originY
    }

    /// Retourne les rectangles de l'image et de sa poignée centrée pile sur l'angle inférieur droit.
    static func imageAndHandleRects(for rendered: ValentineRenderedImage, in textView: NSTextView) -> (imageRect: NSRect, handleRect: NSRect)? {
        guard let layoutManager = textView.layoutManager else {
            return nil
        }

        let glyphRange = layoutManager.glyphRange(forCharacterRange: rendered.lineRange, actualCharacterRange: nil)
        guard glyphRange.length > 0 else { return nil }

        let origin = textView.textContainerOrigin

        var resolvedAnchorY: CGFloat?
        layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, _, stop in
            resolvedAnchorY = blockTopY(for: lineRect, originY: origin.y)
            stop.pointee = true
        }

        guard let anchorY = resolvedAnchorY else { return nil }

        let imageRect = NSRect(
            x: origin.x,
            y: anchorY + verticalPadding,
            width: rendered.imageSize.width,
            height: rendered.imageSize.height
        )

        let halfHandle = handleSize / 2
        let handleRect = NSRect(
            x: imageRect.maxX - halfHandle,
            y: imageRect.maxY - halfHandle,
            width: handleSize,
            height: handleSize
        )

        return (imageRect, handleRect)
    }

    /// Liste toutes les images rendues actuellement présentes dans le `textStorage` avec leurs cadres à l'écran.
    static func visibleImageLayouts(in textView: NSTextView) -> [(rendered: ValentineRenderedImage, imageRect: NSRect, handleRect: NSRect)] {
        guard let textStorage = textView.textStorage else { return [] }
        let fullRange = NSRange(location: 0, length: textStorage.length)
        guard fullRange.length > 0 else { return [] }

        var layouts: [(ValentineRenderedImage, NSRect, NSRect)] = []
        textStorage.enumerateAttribute(.valentineImage, in: fullRange, options: []) { value, _, _ in
            guard let rendered = value as? ValentineRenderedImage,
                  let rects = imageAndHandleRects(for: rendered, in: textView) else {
                return
            }
            layouts.append((rendered, rects.imageRect, rects.handleRect))
        }
        return layouts
    }

    /// Dessine les images rendues alignées à gauche dans la colonne de l'éditeur.
    static func drawImages(in textView: NSTextView, dirtyRect: NSRect, activeResizeOverride: (rawPath: String, size: CGSize)? = nil) {
        guard let textStorage = textView.textStorage,
              let layoutManager = textView.layoutManager else {
            return
        }

        let fullRange = NSRange(location: 0, length: textStorage.length)
        guard fullRange.length > 0 else { return }

        let origin = textView.textContainerOrigin
        let columnX = origin.x
        let columnWidth = textView.textContainer?.size.width ?? max(0, textView.bounds.width - (columnX * 2))
        let selection = textView.selectedRange()
        let snapshot = ValentineTypographySettings.shared.snapshot
        let captionColor = snapshot.secondaryTextColor
        let imageBorderColor = snapshot.borderColor
        let activeSelectionBorderColor = selectionBorderColor

        textView.effectiveAppearance.performAsCurrentDrawingAppearance {
            textStorage.enumerateAttribute(.valentineImage, in: fullRange, options: []) { value, attrRange, _ in
                guard let rendered = value as? ValentineRenderedImage else { return }

                let glyphRange = layoutManager.glyphRange(forCharacterRange: attrRange, actualCharacterRange: nil)
                guard glyphRange.length > 0 else { return }

                var resolvedAnchorY: CGFloat?
                layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, _, stop in
                    resolvedAnchorY = blockTopY(for: lineRect, originY: origin.y)
                    stop.pointee = true
                }

                guard let anchorY = resolvedAnchorY else { return }

                let effectiveSize: CGSize
                if let override = activeResizeOverride, override.rawPath == rendered.rawPath {
                    effectiveSize = override.size
                } else {
                    effectiveSize = rendered.imageSize
                }

                let imageX = columnX
                let imageY = anchorY + verticalPadding
                let imageRect = NSRect(
                    x: imageX,
                    y: imageY,
                    width: effectiveSize.width,
                    height: effectiveSize.height
                )

                let totalRect = NSRect(
                    x: columnX,
                    y: anchorY,
                    width: columnWidth,
                    height: max(rendered.totalBlockHeight, effectiveSize.height + rendered.captionHeight + verticalPadding * 2)
                )
                guard totalRect.insetBy(dx: -14, dy: -14).intersects(dirtyRect) else { return }

                if let image = ValentineImageStore.shared.cachedOrSynchronouslyLoadedImage(at: rendered.resolvedURL) {
                    NSGraphicsContext.saveGraphicsState()
                    let clipPath = NSBezierPath(roundedRect: imageRect, xRadius: cornerRadius, yRadius: cornerRadius)
                    clipPath.addClip()
                    image.draw(
                        in: imageRect,
                        from: NSRect(origin: .zero, size: image.size),
                        operation: .sourceOver,
                        fraction: 1.0,
                        respectFlipped: true,
                        hints: [.interpolation: NSImageInterpolation.high]
                    )
                    NSGraphicsContext.restoreGraphicsState()
                } else {
                    let placeholderPath = NSBezierPath(roundedRect: imageRect, xRadius: cornerRadius, yRadius: cornerRadius)
                    NSColor.labelColor.withAlphaComponent(0.05).setFill()
                    placeholderPath.fill()
                }

                let isResizingThis = activeResizeOverride?.rawPath == rendered.rawPath
                let isSelected = isResizingThis || (selection.length > 0 && NSIntersectionRange(selection, rendered.lineRange).length > 0)
                let activeBorderWidth: CGFloat = isSelected ? 2.0 : borderWidth
                let insetRect = imageRect.insetBy(dx: activeBorderWidth / 2, dy: activeBorderWidth / 2)
                let innerRadius = max(0, cornerRadius - (activeBorderWidth / 2))
                let strokePath = NSBezierPath(roundedRect: insetRect, xRadius: innerRadius, yRadius: innerRadius)
                strokePath.lineWidth = activeBorderWidth
                (isSelected ? activeSelectionBorderColor : imageBorderColor).setStroke()
                strokePath.stroke()

                if !rendered.altText.isEmpty {
                    let paragraph = NSMutableParagraphStyle()
                    paragraph.alignment = .left
                    paragraph.lineBreakMode = .byTruncatingTail

                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: captionFont,
                        .foregroundColor: captionColor,
                        .paragraphStyle: paragraph
                    ]
                    let captionRect = NSRect(
                        x: imageX,
                        y: imageRect.maxY + captionSpacing,
                        width: max(0, columnWidth),
                        height: rendered.captionHeight
                    )
                    (rendered.altText as NSString).draw(in: captionRect, withAttributes: attrs)
                }
            }
        }
    }

    // MARK: - Détection de clic et sélection

    static func renderedImage(at point: NSPoint, in textView: NSTextView) -> ValentineRenderedImage? {
        for layout in visibleImageLayouts(in: textView) {
            let hitRect = NSRect(
                x: layout.imageRect.minX,
                y: layout.imageRect.minY,
                width: layout.imageRect.width,
                height: layout.imageRect.height + layout.rendered.captionHeight
            )
            if hitRect.contains(point) || layout.handleRect.contains(point) {
                return layout.rendered
            }
        }
        return nil
    }

    static func selectedRenderedImage(in textView: NSTextView) -> ValentineRenderedImage? {
        guard let textStorage = textView.textStorage, textStorage.length > 0 else { return nil }
        let selection = textView.selectedRange()
        let safeLoc = min(max(0, selection.location), textStorage.length - 1)
        return textStorage.attribute(.valentineImage, at: safeLoc, effectiveRange: nil) as? ValentineRenderedImage
    }

    // MARK: - Dimensions rapides via ImageIO

    private static func imageDimensions(at url: URL, onAsyncImageReady: (() -> Void)?) -> CGSize? {
        if let cached = ValentineImageStore.shared.cachedImage(for: url) {
            return pixelSize(of: cached)
        }

        if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
           let height = properties[kCGImagePropertyPixelHeight] as? CGFloat,
           width > 0, height > 0 {
            ValentineImageStore.shared.loadImage(at: url) { _ in
                onAsyncImageReady?()
            }
            return CGSize(width: width, height: height)
        }

        if let image = ValentineImageStore.shared.cachedOrSynchronouslyLoadedImage(at: url) {
            return pixelSize(of: image)
        }

        return nil
    }

    private static func pixelSize(of image: NSImage) -> CGSize {
        if let rep = image.representations.first, rep.pixelsWide > 0, rep.pixelsHigh > 0 {
            return CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
        }
        return image.size
    }
}
