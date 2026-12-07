import AppKit

final class ValentineImageResizeHandleView: NSView {
    var renderedImage: ValentineRenderedImage?
    var onDragBegan: ((ValentineRenderedImage, NSPoint) -> Void)?
    var onDragChanged: ((NSPoint) -> Void)?
    var onDragEnded: (() -> Void)?
    var onDoubleClickReset: ((ValentineRenderedImage) -> Void)?

    private(set) var isPointerInside = false
    private var isDragging = false
    private var trackingArea: NSTrackingArea?
    private let iconView = NSImageView()
    private var glassEffectView: NSView?

    static var grabHoverCursor: NSCursor { .openHand }
    static var grabbingDragCursor: NSCursor { .closedHand }

    convenience init() {
        self.init(frame: .zero)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }

    private func setupView() {
        wantsLayer = true
        alphaValue = 0
        isHidden = true
        toolTip = "Glisser pour redimensionner (double-clic pour réinitialiser)"

        let cornerRadius = ImageRenderer.handleSize / 2

        if #available(macOS 26.0, *) {
            let glassView = NSGlassEffectView(frame: bounds)
            glassView.autoresizingMask = [.width, .height]
            glassView.cornerRadius = cornerRadius
            glassView.style = .regular
            addSubview(glassView)
            glassEffectView = glassView
        } else {
            let visualEffect = NSVisualEffectView(frame: bounds)
            visualEffect.autoresizingMask = [.width, .height]
            visualEffect.material = .hudWindow
            visualEffect.blendingMode = .withinWindow
            visualEffect.state = .active
            visualEffect.wantsLayer = true
            visualEffect.layer?.cornerRadius = cornerRadius
            visualEffect.layer?.masksToBounds = true
            addSubview(visualEffect)
        }

        layer?.cornerRadius = cornerRadius
        layer?.borderWidth = 0.75
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.16
        layer?.shadowRadius = 3.0
        layer?.shadowOffset = CGSize(width: 0, height: -1)

        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
        iconView.image = NSImage(
            systemSymbolName: "arrow.up.left.and.arrow.down.right",
            accessibilityDescription: "Redimensionner l'image"
        )?.withSymbolConfiguration(symbolConfig)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        updateAppearance()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    func updateAppearance() {
        let settings = ValentineTypographySettings.shared
        let colors = ValentineFloatingHandlePalette.colors(
            preset: settings.backgroundPreset,
            accent: settings.snapshot.accentColor,
            isHovered: isPointerInside,
            isActive: isDragging
        )

        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = colors.fill.cgColor
            layer?.borderColor = colors.border.cgColor
            iconView.contentTintColor = colors.icon
            if #available(macOS 26.0, *), let glass = glassEffectView as? NSGlassEffectView {
                glass.tintColor = colors.glassTint
            }
        }
    }

    func setHandleVisible(_ visible: Bool, animated: Bool) {
        let targetAlpha: CGFloat = visible ? 1.0 : 0.0
        guard abs(alphaValue - targetAlpha) > 0.01 || isHidden == visible else { return }

        if visible {
            isHidden = false
        }

        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                self.animator().alphaValue = targetAlpha
            } completionHandler: { [weak self] in
                if targetAlpha == 0 {
                    self?.isHidden = true
                }
            }
        } else {
            alphaValue = targetAlpha
            isHidden = !visible
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: Self.grabHoverCursor)
    }

    override func cursorUpdate(with event: NSEvent) {
        Self.grabHoverCursor.set()
    }

    override func mouseEntered(with event: NSEvent) {
        isPointerInside = true
        updateAppearance()
        Self.grabHoverCursor.set()
        (superview as? ValentineTextView)?.updateImageResizeHandles()
    }

    override func mouseExited(with event: NSEvent) {
        isPointerInside = false
        updateAppearance()
        NSCursor.iBeam.set()
        (superview as? ValentineTextView)?.updateImageResizeHandles()
    }

    override func mouseDown(with event: NSEvent) {
        guard let renderedImage else { return }
        if event.clickCount == 2 {
            onDoubleClickReset?(renderedImage)
            return
        }

        isDragging = true
        updateAppearance()
        Self.grabbingDragCursor.push()
        defer { NSCursor.pop() }

        onDragBegan?(renderedImage, event.locationInWindow)

        guard let window else { return }
        var keepTracking = true
        while keepTracking {
            guard let nextEvent = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) else { break }
            switch nextEvent.type {
            case .leftMouseDragged:
                Self.grabbingDragCursor.set()
                onDragChanged?(nextEvent.locationInWindow)
            case .leftMouseUp:
                keepTracking = false
            default:
                break
            }
        }

        isDragging = false
        updateAppearance()
        onDragEnded?()
    }
}
