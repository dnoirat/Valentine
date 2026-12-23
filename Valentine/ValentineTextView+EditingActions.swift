import AppKit
import Quartz
import UniformTypeIdentifiers

extension ValentineTextView {
    // MARK: - Collage et glisser-déposer d'images (JPG / PNG)

    override func paste(_ sender: Any?) {
            let sel = selectedRange()
            if sel.length > 0 {
                let effectiveRange = HeadingRenderer.expandedSelectionRange(for: sel, in: self)
                if effectiveRange != sel {
                    setSelectedRange(effectiveRange)
                }
            } else {
                let adjustedLoc = HeadingRenderer.adjustedPasteLocation(for: sel, in: self)
                if adjustedLoc != sel.location, let storage = textStorage {
                    let nsText = storage.string as NSString
                    if adjustedLoc == nsText.length && nsText.length > 0 && nsText.character(at: nsText.length - 1) != 10 {
                        let targetRange = NSRange(location: adjustedLoc, length: 0)
                        if shouldChangeText(in: targetRange, replacementString: "\n") {
                            storage.replaceCharacters(in: targetRange, with: "\n")
                            didChangeText()
                        }
                        setSelectedRange(NSRange(location: storage.length, length: 0))
                    } else {
                        setSelectedRange(NSRange(location: adjustedLoc, length: 0))
                    }
                }
            }

            if handleImagesFromPasteboard(NSPasteboard.general, at: selectedRange()) {
                return
            }
            pasteAsPlainText(sender)
        }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if canReadImageFromPasteboard(sender.draggingPasteboard) {
            return .copy
        }
        return super.draggingEntered(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        if canReadImageFromPasteboard(sender.draggingPasteboard) {
            let point = convert(sender.draggingLocation, from: nil)
            let dropCharIndex = characterIndexForInsertion(at: point)
            setSelectedRange(NSRange(location: dropCharIndex, length: 0))
            return .copy
        }
        return super.draggingUpdated(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let point = convert(sender.draggingLocation, from: nil)
        let dropCharIndex = characterIndexForInsertion(at: point)
        let targetRange = NSRange(location: dropCharIndex, length: 0)

        if handleImagesFromPasteboard(sender.draggingPasteboard, at: targetRange) {
            window?.makeFirstResponder(self)
            return true
        }
        return super.performDragOperation(sender)
    }

    func presentImagePickerPanel() {
        let panel = NSOpenPanel()
        panel.title = "Insérer une image"
        panel.prompt = "Insérer"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.png, .jpeg]

        let handleSelection: ([URL]) -> Void = { [weak self] urls in
            guard let self, !urls.isEmpty else { return }
            self.window?.makeFirstResponder(self)
            self.importAndInsertImageFiles(urls, at: self.selectedRange())
        }

        if let window {
            panel.beginSheetModal(for: window) { response in
                if response == .OK {
                    handleSelection(panel.urls)
                }
            }
        } else if panel.runModal() == .OK {
            handleSelection(panel.urls)
        }
    }

    private func canReadImageFromPasteboard(_ pasteboard: NSPasteboard) -> Bool {
        if let urls = supportedImageURLs(from: pasteboard), !urls.isEmpty {
            return true
        }
        return pasteboard.canReadObject(forClasses: [NSImage.self], options: nil)
    }

    private func supportedImageURLs(from pasteboard: NSPasteboard) -> [URL]? {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true
        ]
        guard let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] else {
            return nil
        }
        let supported = urls.filter { ValentineImageStore.isSupportedImageURL($0) }
        return supported.isEmpty ? nil : supported
    }

    private func handleImagesFromPasteboard(_ pasteboard: NSPasteboard, at range: NSRange) -> Bool {
        if let fileURLs = supportedImageURLs(from: pasteboard) {
            importAndInsertImageFiles(fileURLs, at: range)
            return true
        }

        guard let images = pasteboard.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
              let firstImage = images.first else {
            return false
        }

        let preferredExt: String = {
            if let types = pasteboard.types,
               types.contains(NSPasteboard.PasteboardType("public.jpeg")),
               !types.contains(.png) {
                return "jpg"
            }
            return "png"
        }()

        guard let saved = try? ValentineImageStore.shared.saveImage(
            firstImage,
            preferredExtension: preferredExt,
            for: activeDocumentURL
        ) else {
            return false
        }

        insertMarkdownImageLinks([saved.relativeMarkdownPath], at: range)
        ValentineWorkspaceManager.shared.refresh()
        return true
    }

    private func importAndInsertImageFiles(_ urls: [URL], at range: NSRange) {
        var markdownPaths: [String] = []
        for url in urls where ValentineImageStore.isSupportedImageURL(url) {
            if let saved = try? ValentineImageStore.shared.importImageFile(from: url, for: activeDocumentURL) {
                markdownPaths.append(saved.relativeMarkdownPath)
            }
        }
        guard !markdownPaths.isEmpty else { return }
        insertMarkdownImageLinks(markdownPaths, at: range)
        ValentineWorkspaceManager.shared.refresh()
    }

    private func insertMarkdownImageLinks(_ relativePaths: [String], at range: NSRange) {
        guard let storage = textStorage else { return }
        let nsText = storage.string as NSString
        let safeLoc = min(max(0, range.location), nsText.length)
        let safeLength = min(range.length, nsText.length - safeLoc)
        let targetRange = NSRange(location: safeLoc, length: safeLength)

        let needsLeadingNewline = safeLoc > 0 && nsText.character(at: safeLoc - 1) != 10
        let afterLoc = safeLoc + safeLength
        let needsTrailingNewline = afterLoc < nsText.length && nsText.character(at: afterLoc) != 10

        let prefix = needsLeadingNewline ? "\n" : ""
        let suffix = needsTrailingNewline ? "\n" : ""
        let linksBlock = relativePaths.map { "![](\($0))" }.joined(separator: "\n")
        let insertion = "\(prefix)\(linksBlock)\(suffix)"

        if shouldChangeText(in: targetRange, replacementString: insertion) {
            storage.replaceCharacters(in: targetRange, with: insertion)
            didChangeText()
            let caretLocation = targetRange.location + (insertion as NSString).length
            setSelectedRange(NSRange(location: caretLocation, length: 0))
            scrollRangeToVisible(NSRange(location: caretLocation, length: 0))
            DispatchQueue.main.async { [weak self] in
                self?.updateImageResizeHandles()
                self?.needsDisplay = true
            }
        }
    }

    // MARK: - Quick Look & menu contextuel

    func openQuickLook(for url: URL) {
        quickLookImageURL = url
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible {
            panel.reloadData()
        } else {
            panel.makeKeyAndOrderFront(nil)
        }
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        true
    }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = self
        panel.delegate = self
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = nil
        panel.delegate = nil
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        quickLookImageURL != nil ? 1 : 0
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        quickLookImageURL as NSURL?
    }

    private func promptEditCaption(for rendered: ValentineRenderedImage) {
        let alert = NSAlert()
        alert.messageText = "Légende de l'image"
        alert.informativeText = "Ce texte s'affiche sous l'image et sert d'attribut alt en Markdown."
        alert.addButton(withTitle: "Enregistrer")
        alert.addButton(withTitle: "Annuler")

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        textField.stringValue = rendered.altText
        textField.placeholderString = "Description ou légende…"
        alert.accessoryView = textField

        let applyCaption: () -> Void = { [weak self] in
            guard let self, let storage = self.textStorage else { return }
            let cleanCaption = textField.stringValue
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "]", with: "")
                .replacingOccurrences(of: "\n", with: " ")

            let replacement = "![\(cleanCaption)](\(rendered.rawPath))"
            if self.shouldChangeText(in: rendered.lineRange, replacementString: replacement) {
                storage.replaceCharacters(in: rendered.lineRange, with: replacement)
                self.didChangeText()
            }
        }

        if let window {
            alert.beginSheetModal(for: window) { response in
                if response == .alertFirstButtonReturn {
                    applyCaption()
                }
            }
        } else if alert.runModal() == .alertFirstButtonReturn {
            applyCaption()
        }
    }

    @objc private func revealContextImageInFinder(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc private func copyContextImage(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL,
              let image = NSImage(contentsOf: url) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
    }

    @objc private func editContextImageCaption(_ sender: NSMenuItem) {
        guard let selected = ImageRenderer.selectedRenderedImage(in: self) else { return }
        promptEditCaption(for: selected)
    }

    @objc private func resetContextImageSize(_ sender: NSMenuItem) {
        guard let selected = ImageRenderer.selectedRenderedImage(in: self) else { return }
        resetImageSize(for: selected)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
            let point = convert(event.locationInWindow, from: nil)
            let clickedImage = ImageRenderer.renderedImage(at: point, in: self)
            if let clickedImage {
                window?.makeFirstResponder(self)
                setSelectedRange(clickedImage.lineRange)
                updateImageResizeHandles()
                needsDisplay = true
            }

            // Récupère le menu natif complet de macOS
            guard let menu = super.menu(for: event) else { return nil }

            // Garde uniquement les actions contextuelles sur image en haut du menu
            if let clickedImage {
                let captionItem = NSMenuItem(
                    title: "Modifier la légende…",
                    action: #selector(editContextImageCaption(_:)),
                    keyEquivalent: ""
                )
                captionItem.target = self

                let resetSizeItem = NSMenuItem(
                    title: "Taille par défaut",
                    action: #selector(resetContextImageSize(_:)),
                    keyEquivalent: ""
                )
                resetSizeItem.target = self
                resetSizeItem.isEnabled = ValentineImageStore.shared.customDisplayWidth(for: clickedImage.rawPath) != nil

                let copyImageItem = NSMenuItem(
                    title: "Copier l'image",
                    action: #selector(copyContextImage(_:)),
                    keyEquivalent: ""
                )
                copyImageItem.target = self
                copyImageItem.representedObject = clickedImage.resolvedURL

                let revealItem = NSMenuItem(
                    title: "Révéler dans le Finder",
                    action: #selector(revealContextImageInFinder(_:)),
                    keyEquivalent: ""
                )
                revealItem.target = self
                revealItem.representedObject = clickedImage.resolvedURL

                menu.insertItem(NSMenuItem.separator(), at: 0)
                menu.insertItem(revealItem, at: 0)
                menu.insertItem(copyImageItem, at: 0)
                menu.insertItem(resetSizeItem, at: 0)
                menu.insertItem(captionItem, at: 0)
            }

            return menu
        }
        // MARK: - Helpers & actions Markdown du menu contextuel

        private func wrapSelection(prefix: String, suffix: String) {
            let sel = selectedRange()
            guard let storage = textStorage, sel.length > 0 else { return }
            let selectedText = (storage.string as NSString).substring(with: sel)
            let replacement = "\(prefix)\(selectedText)\(suffix)"
            if shouldChangeText(in: sel, replacementString: replacement) {
                storage.replaceCharacters(in: sel, with: replacement)
                setSelectedRange(NSRange(location: sel.location + (prefix as NSString).length, length: sel.length))
                didChangeText()
            }
        }

        private func toggleLinePrefix(_ prefix: String) {
            let sel = selectedRange()
            guard let storage = textStorage else { return }
            let nsText = storage.string as NSString
            let lineRange = nsText.lineRange(for: sel)
            let lineText = nsText.substring(with: lineRange)

            let replacement: String
            if lineText.hasPrefix(prefix) {
                replacement = String(lineText.dropFirst(prefix.count))
            } else {
                replacement = prefix + lineText
            }

            if shouldChangeText(in: lineRange, replacementString: replacement) {
                storage.replaceCharacters(in: lineRange, with: replacement)
                let newLocation = max(lineRange.location, sel.location + (replacement as NSString).length - (lineText as NSString).length)
                setSelectedRange(NSRange(location: newLocation, length: 0))
                didChangeText()
            }
        }

        @objc private func contextMenuToggleBold(_ sender: Any?) {
            wrapSelection(prefix: "**", suffix: "**")
        }

        @objc private func contextMenuToggleItalic(_ sender: Any?) {
            wrapSelection(prefix: "*", suffix: "*")
        }

        @objc private func contextMenuToggleStrikethrough(_ sender: Any?) {
            wrapSelection(prefix: "~~", suffix: "~~")
        }

        @objc private func contextMenuToggleHighlight(_ sender: Any?) {
            wrapSelection(prefix: "==", suffix: "==")
        }

        @objc private func contextMenuToggleInlineCode(_ sender: Any?) {
            wrapSelection(prefix: "`", suffix: "`")
        }

        @objc private func contextMenuInsertLink(_ sender: Any?) {
            MarkdownFormatter.editLink(at: selectedRange().location, in: self)
        }

        @objc private func contextMenuEditLink(_ sender: NSMenuItem) {
            guard let charIndex = sender.representedObject as? Int else { return }
            MarkdownFormatter.editLink(at: charIndex, in: self)
        }

        @objc private func contextMenuToggleBlockquote(_ sender: Any?) {
            toggleLinePrefix("> ")
        }

        @objc private func contextMenuToggleBulletList(_ sender: Any?) {
            toggleLinePrefix("- ")
        }

        @objc private func contextMenuToggleTaskList(_ sender: Any?) {
            toggleLinePrefix("- [ ] ")
        }

        @objc private func contextMenuInsertRule(_ sender: Any?) {
            let sel = selectedRange()
            let rule = "\n---\n"
            if shouldChangeText(in: sel, replacementString: rule) {
                replaceCharacters(in: sel, with: rule)
                didChangeText()
            }
        }
    
    // MARK: - Raccourcis clavier d'édition (⌥↑ / ⌥↓, ⌘/ et auto-fermeture)

    enum LineMoveDirection {
        case up
        case down
    }

    @discardableResult
    func moveSelectedLines(direction: LineMoveDirection) -> Bool {
        guard isEditable, let storage = textStorage else { return false }

        let nsText = storage.string as NSString
        guard nsText.length > 0 else { return false }

        let selection = selectedRange()
        guard !TableRenderer.isLocationInsideTable(selection.location, in: self) else {
            return false
        }

        let blockRange = nsText.lineRange(for: selection)
        let selectionOffsetInBlock = selection.location - blockRange.location

        switch direction {
        case .up:
            guard blockRange.location > 0 else { return true }
            let prevLineRange = nsText.lineRange(for: NSRange(location: blockRange.location - 1, length: 0))
            let combinedRange = NSRange(location: prevLineRange.location, length: prevLineRange.length + blockRange.length)

            let prevText = nsText.substring(with: prevLineRange)
            let blockText = nsText.substring(with: blockRange)

            let swappedText: String
            let newBlockStart: Int
            if blockText.hasSuffix("\n") {
                swappedText = blockText + prevText
                newBlockStart = prevLineRange.location
            } else {
                let cleanPrev = prevText.hasSuffix("\n") ? String(prevText.dropLast()) : prevText
                swappedText = blockText + "\n" + cleanPrev
                newBlockStart = prevLineRange.location
            }

            if shouldChangeText(in: combinedRange, replacementString: swappedText) {
                storage.replaceCharacters(in: combinedRange, with: swappedText)
                didChangeText()
                let newSelection = NSRange(location: newBlockStart + selectionOffsetInBlock, length: selection.length)
                setSelectedRange(newSelection)
                scrollRangeToVisible(newSelection)
                centerCurrentLineIfNeeded(animated: false)
            }
            return true

        case .down:
            let blockEnd = NSMaxRange(blockRange)
            guard blockEnd < nsText.length else { return true }
            let nextLineRange = nsText.lineRange(for: NSRange(location: blockEnd, length: 0))
            let combinedRange = NSRange(location: blockRange.location, length: blockRange.length + nextLineRange.length)

            let blockText = nsText.substring(with: blockRange)
            let nextText = nsText.substring(with: nextLineRange)

            let swappedText: String
            let newBlockStart: Int
            if nextText.hasSuffix("\n") {
                swappedText = nextText + blockText
                newBlockStart = blockRange.location + (nextText as NSString).length
            } else {
                let cleanBlock = blockText.hasSuffix("\n") ? String(blockText.dropLast()) : blockText
                swappedText = nextText + "\n" + cleanBlock
                newBlockStart = blockRange.location + (nextText as NSString).length + 1
            }

            if shouldChangeText(in: combinedRange, replacementString: swappedText) {
                storage.replaceCharacters(in: combinedRange, with: swappedText)
                didChangeText()
                let newSelection = NSRange(location: newBlockStart + selectionOffsetInBlock, length: selection.length)
                setSelectedRange(newSelection)
                scrollRangeToVisible(newSelection)
                centerCurrentLineIfNeeded(animated: false)
            }
            return true
        }
    }

    @discardableResult
    func toggleMarkdownComment() -> Bool {
        guard isEditable, let storage = textStorage else { return false }

        let nsText = storage.string as NSString
        let selection = selectedRange()

        // Cas 1 : Sélection active -> entoure ou retire %% ... %%
        if selection.length > 0 {
            let selectedText = nsText.substring(with: selection)

            if selectedText.hasPrefix("%%") && selectedText.hasSuffix("%%") && selectedText.count >= 4 {
                let inner = String(selectedText.dropFirst(2).dropLast(2))
                if shouldChangeText(in: selection, replacementString: inner) {
                    storage.replaceCharacters(in: selection, with: inner)
                    didChangeText()
                    setSelectedRange(NSRange(location: selection.location, length: (inner as NSString).length))
                }
                return true
            }

            if selection.location >= 2 && NSMaxRange(selection) + 2 <= nsText.length {
                let outerRange = NSRange(location: selection.location - 2, length: selection.length + 4)
                let outerText = nsText.substring(with: outerRange)
                if outerText.hasPrefix("%%") && outerText.hasSuffix("%%") {
                    if shouldChangeText(in: outerRange, replacementString: selectedText) {
                        storage.replaceCharacters(in: outerRange, with: selectedText)
                        didChangeText()
                        setSelectedRange(NSRange(location: outerRange.location, length: selection.length))
                    }
                    return true
                }
            }

            let wrapped = "%%\(selectedText)%%"
            if shouldChangeText(in: selection, replacementString: wrapped) {
                storage.replaceCharacters(in: selection, with: wrapped)
                didChangeText()
                setSelectedRange(NSRange(location: selection.location + 2, length: selection.length))
            }
            return true
        }

        // Cas 2 : Curseur sans sélection -> commente ou décommente la ligne courante
        let lineRange = nsText.lineRange(for: selection)
        let rawLine = nsText.substring(with: lineRange)
        let hasNewline = rawLine.hasSuffix("\n")
        let lineBody = hasNewline ? String(rawLine.dropLast()) : rawLine
        let trimmed = lineBody.trimmingCharacters(in: .whitespaces)

        let leadingSpacesCount = lineBody.prefix(while: { $0 == " " || $0 == "\t" }).count
        let leadingSpaces = String(lineBody.prefix(leadingSpacesCount))

        let newLineBody: String
        let caretDelta: Int
        if trimmed.hasPrefix("%%") && trimmed.hasSuffix("%%") && trimmed.count >= 4 {
            let uncommented = String(trimmed.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespaces)
            newLineBody = leadingSpaces + uncommented
            caretDelta = -2
        } else {
            newLineBody = "\(leadingSpaces)%%\(trimmed)%%"
            caretDelta = 2
        }

        let replacement = hasNewline ? (newLineBody + "\n") : newLineBody
        if shouldChangeText(in: lineRange, replacementString: replacement) {
            storage.replaceCharacters(in: lineRange, with: replacement)
            didChangeText()
            let maxCaret = lineRange.location + (newLineBody as NSString).length
            let nextCaret = min(max(lineRange.location, selection.location + caretDelta), maxCaret)
            setSelectedRange(NSRange(location: nextCaret, length: 0))
        }
        return true
    }

    func handleSmartPairTyping(_ char: String) -> Bool {
        guard isEditable, let storage = textStorage else { return false }

        let pairs: [String: String] = [
            "[": "]",
            "{": "}",
            "`": "`"
        ]
        let wrapOnlyPairs: [String: String] = [
            "(": ")",
            "\"": "\"",
            "'": "'",
            "«": "»"
        ]
        let closingChars: Set<String> = ["]", "}", "`"]

        let nsText = storage.string as NSString
        let selection = selectedRange()

        // 1. Saut par-dessus le caractère fermant pour ], }, `
        if selection.length == 0,
           closingChars.contains(char),
           selection.location < nsText.length {
            let nextChar = nsText.substring(with: NSRange(location: selection.location, length: 1))
            if nextChar == char {
                setSelectedRange(NSRange(location: selection.location + 1, length: 0))
                return true
            }
        }

        // 2. Encadrement d'une sélection active avec « … » lors de la frappe de "
        if char == "\"", ValentineTypographySettings.shared.isFrenchQuotesEnabled {
            guard selection.length > 0 else { return false }

            let opening = "«"
            let closing = "»"
            let innerPadding = "\u{00A0}"
            let selectedText = nsText.substring(with: selection)
            let wrapped = "\(opening)\(innerPadding)\(selectedText)\(innerPadding)\(closing)"

            if shouldChangeText(in: selection, replacementString: wrapped) {
                storage.replaceCharacters(in: selection, with: wrapped)
                didChangeText()
                let offset = (opening as NSString).length + (innerPadding as NSString).length
                setSelectedRange(NSRange(location: selection.location + offset, length: selection.length))
            }
            return true
        }

        // 3. Encadrement d'une sélection active avec (, ", ' ou « (sans auto-fermeture sans sélection)
        if let wrapClosing = wrapOnlyPairs[char] {
            guard selection.length > 0 else { return false }
            let selectedText = nsText.substring(with: selection)
            let wrapped = "\(char)\(selectedText)\(wrapClosing)"
            if shouldChangeText(in: selection, replacementString: wrapped) {
                storage.replaceCharacters(in: selection, with: wrapped)
                didChangeText()
                let offset = (char as NSString).length
                setSelectedRange(NSRange(location: selection.location + offset, length: selection.length))
            }
            return true
        }

        // 4. Auto-fermeture des paires restantes ([, {, `)
        guard let closing = pairs[char] else { return false }

        if selection.length > 0 {
            let selectedText = nsText.substring(with: selection)
            let wrapped = "\(char)\(selectedText)\(closing)"
            if shouldChangeText(in: selection, replacementString: wrapped) {
                storage.replaceCharacters(in: selection, with: wrapped)
                didChangeText()
                let offset = (char as NSString).length
                setSelectedRange(NSRange(location: selection.location + offset, length: selection.length))
            }
            return true
        } else {
            if char == "`", selection.location >= 2 {
                let prevTwo = nsText.substring(with: NSRange(location: selection.location - 2, length: 2))
                if prevTwo == "``" {
                    return false
                }
            }

            let pairText = "\(char)\(closing)"
            if shouldChangeText(in: selection, replacementString: pairText) {
                storage.replaceCharacters(in: selection, with: pairText)
                didChangeText()
                let offset = (char as NSString).length
                setSelectedRange(NSRange(location: selection.location + offset, length: 0))
            }
            return true
        }
    }
}
