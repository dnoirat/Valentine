import Foundation

// MARK: - Convertisseur Markdown -> HTML autonome

enum ValentineMarkdownHTMLConverter {
    private static let commentRegex = try! NSRegularExpression(pattern: #"%%[\s\S]*?%%"#)
    private static let headingRegex = try! NSRegularExpression(pattern: #"^(#{1,6})[ \t]+(.*)$"#)
    private static let hrRegex = try! NSRegularExpression(pattern: #"^[ \t]*([-*_])(?:\s*\1){2,}[ \t]*$"#)
    private static let taskRegex = try! NSRegularExpression(pattern: #"^([ \t]*)[-*+][ \t]+\[([ xX])\][ \t]+(.*)$"#)
    private static let bulletRegex = try! NSRegularExpression(pattern: #"^([ \t]*)[-*+][ \t]+(.*)$"#)
    private static let numberedRegex = try! NSRegularExpression(pattern: #"^([ \t]*)\d+\.[ \t]+(.*)$"#)
    private static let blockquoteLineRegex = try! NSRegularExpression(pattern: #"^[ \t]*((?:>[ \t]*)+)(.*)$"#)
    private static let footnoteDefRegex = try! NSRegularExpression(pattern: #"^\[\^([^\]]+)\]:[ \t]*(.*)$"#)
    private static let footnoteRefRegex = try! NSRegularExpression(pattern: #"\[\^([^\]]+)\]"#)
    private static let imageLineRegex = try! NSRegularExpression(pattern: #"^[ \t]*!\[([^\]]*)\]\(([^)\s]+)(?:\s+"([^"]*)")?\)[ \t]*$"#)
    private static let separatorCellRegex = try! NSRegularExpression(pattern: #"^:?-{3,}:?$"#)

    static func convert(
        markdown: String,
        documentTitle: String,
        sourceFileURL: URL?
    ) -> String {
        let cleanedMarkdown = stripCommentsOutsideCode(in: markdown)
            .replacingOccurrences(of: "<<", with: "«")
            .replacingOccurrences(of: ">>", with: "»")
        let lines = cleanedMarkdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")

        var definedOrder: [String] = []
        var footnoteDefinitions: [String: String] = [:]
        var bodyLines: [String] = []

        var inCodeFence = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                inCodeFence.toggle()
                bodyLines.append(line)
                continue
            }

            if !inCodeFence,
               let fnMatch = footnoteDefRegex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
                let ns = line as NSString
                let id = ns.substring(with: fnMatch.range(at: 1))
                let content = ns.substring(with: fnMatch.range(at: 2))
                if footnoteDefinitions[id] == nil {
                    definedOrder.append(id)
                }
                footnoteDefinitions[id] = content
                continue
            }

            bodyLines.append(line)
        }

        let fullBodyText = bodyLines.joined(separator: "\n")
        let fullBodyNS = fullBodyText as NSString
        var orderedFootnoteIDs: [String] = []
        footnoteRefRegex.enumerateMatches(in: fullBodyText, range: NSRange(location: 0, length: fullBodyNS.length)) { match, _, _ in
            guard let match else { return }
            let id = fullBodyNS.substring(with: match.range(at: 1))
            if !orderedFootnoteIDs.contains(id) {
                orderedFootnoteIDs.append(id)
            }
        }
        for id in definedOrder where !orderedFootnoteIDs.contains(id) {
            orderedFootnoteIDs.append(id)
        }

        var footnoteNumbers: [String: Int] = [:]
        for (idx, id) in orderedFootnoteIDs.enumerated() {
            footnoteNumbers[id] = idx + 1
        }

        var htmlBlocks: [String] = []
        var index = 0

        while index < bodyLines.count {
            let line = bodyLines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                index += 1
                continue
            }

            if trimmed.hasPrefix("```") {
                let language = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                index += 1
                while index < bodyLines.count {
                    let current = bodyLines[index]
                    if current.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        index += 1
                        break
                    }
                    codeLines.append(current)
                    index += 1
                }
                let escapedCode = escapeHTML(codeLines.joined(separator: "\n"))
                let langAttr = language.isEmpty ? "" : " class=\"language-\(escapeHTML(language))\""
                htmlBlocks.append("<pre><code\(langAttr)>\(escapedCode)</code></pre>")
                continue
            }

            if index + 1 < bodyLines.count,
               let alignments = parseTableSeparator(bodyLines[index + 1]),
               let headerCells = parseTableRow(line, expectedColumns: alignments.count) {
                var bodyRows: [[String]] = []
                index += 2
                while index < bodyLines.count {
                    let candidate = bodyLines[index]
                    let candidateTrimmed = candidate.trimmingCharacters(in: .whitespaces)
                    guard !candidateTrimmed.isEmpty,
                          candidateTrimmed.contains("|"),
                          let cells = parseTableRow(candidate, expectedColumns: alignments.count) else {
                        break
                    }
                    bodyRows.append(cells)
                    index += 1
                }

                htmlBlocks.append(renderTableHTML(
                    headers: headerCells,
                    alignments: alignments,
                    rows: bodyRows,
                    footnoteNumbers: footnoteNumbers
                ))
                continue
            }

            let nsLine = line as NSString
            if let imgMatch = imageLineRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) {
                let alt = nsLine.substring(with: imgMatch.range(at: 1))
                let rawPath = nsLine.substring(with: imgMatch.range(at: 2))
                let resolvedSrc = resolveImageSource(rawPath, relativeTo: sourceFileURL)
                let escapedAlt = escapeHTML(alt)
                if alt.isEmpty {
                    htmlBlocks.append("<figure><img src=\"\(resolvedSrc)\" alt=\"\"></figure>")
                } else {
                    htmlBlocks.append("<figure><img src=\"\(resolvedSrc)\" alt=\"\(escapedAlt)\"><figcaption>\(escapedAlt)</figcaption></figure>")
                }
                index += 1
                continue
            }

            if hrRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) != nil {
                htmlBlocks.append("<hr>")
                index += 1
                continue
            }

            if let hMatch = headingRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) {
                let level = hMatch.range(at: 1).length
                let titleRaw = nsLine.substring(with: hMatch.range(at: 2))
                let titleHTML = formatInline(titleRaw, footnoteNumbers: footnoteNumbers)
                htmlBlocks.append("<h\(level)>\(titleHTML)</h\(level)>")
                index += 1
                continue
            }

            if blockquoteLineRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) != nil {
                var quoteLines: [String] = []
                while index < bodyLines.count {
                    let candidate = bodyLines[index]
                    let nsCand = candidate as NSString
                    guard blockquoteLineRegex.firstMatch(in: candidate, range: NSRange(location: 0, length: nsCand.length)) != nil else {
                        break
                    }
                    quoteLines.append(stripOneQuoteMarker(from: candidate))
                    index += 1
                }
                let innerHTML = renderBlockquoteContentHTML(lines: quoteLines, footnoteNumbers: footnoteNumbers)
                htmlBlocks.append("<blockquote>\n\(innerHTML)\n</blockquote>")
                continue
            }

            if isListLine(line) {
                let listHTML = parseNestedListHTML(
                    lines: bodyLines,
                    index: &index,
                    footnoteNumbers: footnoteNumbers
                )
                htmlBlocks.append(listHTML)
                continue
            }

            var paragraphLines: [String] = []
            while index < bodyLines.count {
                let candidate = bodyLines[index]
                let candTrimmed = candidate.trimmingCharacters(in: .whitespaces)
                if candTrimmed.isEmpty || startsSpecialBlock(candidate, nextLine: index + 1 < bodyLines.count ? bodyLines[index + 1] : nil) {
                    break
                }
                paragraphLines.append(candTrimmed)
                index += 1
            }
            let paragraphHTML = paragraphLines
                .map { formatInline($0, footnoteNumbers: footnoteNumbers) }
                .joined(separator: "<br>\n")
            htmlBlocks.append("<p>\(paragraphHTML)</p>")
        }

        if !orderedFootnoteIDs.isEmpty {
            var notesHTML = "<section class=\"footnotes\">\n<hr>\n<ol>\n"
            for id in orderedFootnoteIDs {
                let defRaw = footnoteDefinitions[id] ?? ""
                let defHTML = formatInline(defRaw, footnoteNumbers: footnoteNumbers)
                let escapedID = escapeHTML(id)
                notesHTML += "<li id=\"fn-\(escapedID)\">\(defHTML) <a href=\"#fnref-\(escapedID)\" class=\"footnote-backref\">↩</a></li>\n"
            }
            notesHTML += "</ol>\n</section>"
            htmlBlocks.append(notesHTML)
        }

        return wrapInDocumentTemplate(title: documentTitle, bodyHTML: htmlBlocks.joined(separator: "\n\n"))
    }

    static func stripCommentsOutsideCode(in markdown: String) -> String {
        let codeRanges = CodeBlockRenderer.findCodeBlockRanges(in: markdown)
        let nsText = markdown as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)

        var matchesToRemove: [NSRange] = []
        commentRegex.enumerateMatches(in: markdown, options: [], range: fullRange) { match, _, _ in
            guard let match else { return }
            let insideCodeBlock = codeRanges.contains { NSIntersectionRange($0, match.range).length > 0 }
            if !insideCodeBlock {
                matchesToRemove.append(match.range)
            }
        }

        guard !matchesToRemove.isEmpty else { return markdown }

        let mutable = NSMutableString(string: markdown)
        for range in matchesToRemove.reversed() {
            mutable.replaceCharacters(in: range, with: "")
        }
        return mutable as String
    }

    private static func startsSpecialBlock(_ line: String, nextLine: String?) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("```") { return true }
        let ns = line as NSString
        let range = NSRange(location: 0, length: ns.length)
        if headingRegex.firstMatch(in: line, range: range) != nil { return true }
        if hrRegex.firstMatch(in: line, range: range) != nil { return true }
        if taskRegex.firstMatch(in: line, range: range) != nil { return true }
        if bulletRegex.firstMatch(in: line, range: range) != nil { return true }
        if numberedRegex.firstMatch(in: line, range: range) != nil { return true }
        if blockquoteLineRegex.firstMatch(in: line, range: range) != nil { return true }
        if imageLineRegex.firstMatch(in: line, range: range) != nil { return true }
        if let nextLine, let sep = parseTableSeparator(nextLine), parseTableRow(line, expectedColumns: sep.count) != nil {
            return true
        }
        return false
    }

    // MARK: - Citations récursives

    private static func stripOneQuoteMarker(from line: String) -> String {
        var s = line
        while s.first == " " || s.first == "\t" {
            s.removeFirst()
        }
        if s.first == ">" {
            s.removeFirst()
            if s.first == " " {
                s.removeFirst()
            }
        }
        return s
    }

    private static func renderBlockquoteContentHTML(
        lines: [String],
        footnoteNumbers: [String: Int]
    ) -> String {
        var blocks: [String] = []
        var i = 0

        while i < lines.count {
            let current = lines[i]
            let trimmed = current.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                i += 1
                continue
            }

            let nsCur = current as NSString
            if blockquoteLineRegex.firstMatch(in: current, range: NSRange(location: 0, length: nsCur.length)) != nil {
                var nestedLines: [String] = []
                while i < lines.count {
                    let cand = lines[i]
                    let nsCand = cand as NSString
                    guard blockquoteLineRegex.firstMatch(in: cand, range: NSRange(location: 0, length: nsCand.length)) != nil else {
                        break
                    }
                    nestedLines.append(stripOneQuoteMarker(from: cand))
                    i += 1
                }
                let nestedHTML = renderBlockquoteContentHTML(lines: nestedLines, footnoteNumbers: footnoteNumbers)
                blocks.append("<blockquote>\n\(nestedHTML)\n</blockquote>")
                continue
            }

            if isListLine(current) {
                let listHTML = parseNestedListHTML(
                    lines: lines,
                    index: &i,
                    footnoteNumbers: footnoteNumbers
                )
                blocks.append(listHTML)
                continue
            }

            var paraLines: [String] = []
            while i < lines.count {
                let cand = lines[i]
                let candTrimmed = cand.trimmingCharacters(in: .whitespaces)
                let nsCand = cand as NSString
                if candTrimmed.isEmpty ||
                   blockquoteLineRegex.firstMatch(in: cand, range: NSRange(location: 0, length: nsCand.length)) != nil ||
                   isListLine(cand) {
                    break
                }
                paraLines.append(candTrimmed)
                i += 1
            }
            let paraHTML = paraLines
                .map { formatInline($0, footnoteNumbers: footnoteNumbers) }
                .joined(separator: "<br>\n")
            blocks.append("<p>\(paraHTML)</p>")
        }

        return blocks.joined(separator: "\n")
    }

    // MARK: - Listes

    private enum HTMLListKind {
        case bullet
        case numbered
        case task
    }

    private struct ParsedHTMLListLine {
        let indentColumns: Int
        let kind: HTMLListKind
        let isChecked: Bool
        let content: String
    }

    private static func isListLine(_ line: String) -> Bool {
        parseListLine(line) != nil
    }

    private static func parseListLine(_ line: String) -> ParsedHTMLListLine? {
        let ns = line as NSString
        let range = NSRange(location: 0, length: ns.length)

        func indentWidth(from rawIndent: String) -> Int {
            rawIndent.reduce(0) { acc, ch in
                acc + (ch == "\t" ? 2 : 1)
            }
        }

        if let tMatch = taskRegex.firstMatch(in: line, range: range) {
            let rawIndent = ns.substring(with: tMatch.range(at: 1))
            let state = ns.substring(with: tMatch.range(at: 2))
            let content = ns.substring(with: tMatch.range(at: 3))
            return ParsedHTMLListLine(
                indentColumns: indentWidth(from: rawIndent),
                kind: .task,
                isChecked: state == "x" || state == "X",
                content: content
            )
        }

        if let bMatch = bulletRegex.firstMatch(in: line, range: range) {
            let rawIndent = ns.substring(with: bMatch.range(at: 1))
            let content = ns.substring(with: bMatch.range(at: 2))
            return ParsedHTMLListLine(
                indentColumns: indentWidth(from: rawIndent),
                kind: .bullet,
                isChecked: false,
                content: content
            )
        }

        if let nMatch = numberedRegex.firstMatch(in: line, range: range) {
            let rawIndent = ns.substring(with: nMatch.range(at: 1))
            let content = ns.substring(with: nMatch.range(at: 2))
            return ParsedHTMLListLine(
                indentColumns: indentWidth(from: rawIndent),
                kind: .numbered,
                isChecked: false,
                content: content
            )
        }

        return nil
    }

    private static func parseNestedListHTML(
        lines: [String],
        index: inout Int,
        footnoteNumbers: [String: Int]
    ) -> String {
        guard index < lines.count, let firstItem = parseListLine(lines[index]) else {
            return ""
        }

        let baseIndent = firstItem.indentColumns
        let listKind = firstItem.kind
        var itemsHTML: [String] = []

        while index < lines.count, let item = parseListLine(lines[index]) {
            if item.indentColumns < baseIndent {
                break
            }
            if item.indentColumns == baseIndent && item.kind != listKind {
                break
            }

            index += 1
            let labelHTML = formatInline(item.content, footnoteNumbers: footnoteNumbers)

            var nestedHTML = ""
            if index < lines.count,
               let nextItem = parseListLine(lines[index]),
               nextItem.indentColumns > baseIndent {
                nestedHTML = "\n" + parseNestedListHTML(
                    lines: lines,
                    index: &index,
                    footnoteNumbers: footnoteNumbers
                )
            }

            switch item.kind {
            case .task:
                let checkedAttr = item.isChecked ? " checked" : ""
                let itemClass = item.isChecked ? "task-item is-checked" : "task-item"
                itemsHTML.append("<li class=\"\(itemClass)\"><input type=\"checkbox\" disabled\(checkedAttr)><span class=\"task-label\">\(labelHTML)\(nestedHTML)</span></li>")
            case .bullet, .numbered:
                itemsHTML.append("<li>\(labelHTML)\(nestedHTML)</li>")
            }
        }

        let openTag: String
        let closeTag: String
        switch listKind {
        case .task:
            openTag = "<ul class=\"task-list\">"
            closeTag = "</ul>"
        case .bullet:
            openTag = "<ul>"
            closeTag = "</ul>"
        case .numbered:
            openTag = "<ol>"
            closeTag = "</ol>"
        }

        return "\(openTag)\n\(itemsHTML.joined(separator: "\n"))\n\(closeTag)"
    }

    // MARK: - Tableaux

    private static func parseTableSeparator(_ line: String) -> [String]? {
        var trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("|") else { return nil }
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        let cells = trimmed.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        guard cells.count >= 2,
              cells.allSatisfy({ separatorCellRegex.firstMatch(in: $0, range: NSRange(location: 0, length: ($0 as NSString).length)) != nil }) else {
            return nil
        }
        return cells.map { cell in
            if cell.hasPrefix(":") && cell.hasSuffix(":") { return "center" }
            if cell.hasSuffix(":") { return "right" }
            return "left"
        }
    }

    private static func parseTableRow(_ line: String, expectedColumns: Int) -> [String]? {
        let nsLine = line as NSString
        var contentEnd = nsLine.length
        while contentEnd > 0 {
            let ch = nsLine.character(at: contentEnd - 1)
            if ch == 10 || ch == 13 {
                contentEnd -= 1
            } else {
                break
            }
        }

        let pipePositions = TableRenderer.unescapedPipePositions(in: nsLine, upTo: contentEnd)
        guard !pipePositions.isEmpty else { return nil }

        var cells: [String] = []
        let hasLeadingPipe = pipePositions.first == 0 ||
            nsLine.substring(with: NSRange(location: 0, length: pipePositions.first!))
                .trimmingCharacters(in: .whitespaces).isEmpty

        if hasLeadingPipe {
            for i in 0..<pipePositions.count {
                let openPipe = pipePositions[i]
                let hasClosePipe = (i + 1) < pipePositions.count
                if !hasClosePipe {
                    let tail = nsLine.substring(with: NSRange(location: openPipe + 1, length: contentEnd - (openPipe + 1)))
                    if tail.trimmingCharacters(in: .whitespaces).isEmpty {
                        break
                    }
                }
                let endLocal = hasClosePipe ? pipePositions[i + 1] : contentEnd
                let raw = nsLine.substring(with: NSRange(location: openPipe + 1, length: endLocal - (openPipe + 1)))
                cells.append(raw.trimmingCharacters(in: .whitespaces))
            }
        } else {
            var currentStart = 0
            for pipePos in pipePositions {
                let raw = nsLine.substring(with: NSRange(location: currentStart, length: pipePos - currentStart))
                cells.append(raw.trimmingCharacters(in: .whitespaces))
                currentStart = pipePos + 1
            }
            if currentStart < contentEnd {
                let tail = nsLine.substring(with: NSRange(location: currentStart, length: contentEnd - currentStart))
                if !tail.trimmingCharacters(in: .whitespaces).isEmpty {
                    cells.append(tail.trimmingCharacters(in: .whitespaces))
                }
            }
        }

        guard cells.count == expectedColumns else { return nil }
        return cells
    }

    private static func renderTableHTML(
        headers: [String],
        alignments: [String],
        rows: [[String]],
        footnoteNumbers: [String: Int]
    ) -> String {
        var html = "<table>\n<thead>\n<tr>\n"
        for (idx, cell) in headers.enumerated() {
            let align = idx < alignments.count ? alignments[idx] : "left"
            html += "<th style=\"text-align:\(align)\">\(formatInline(cell, footnoteNumbers: footnoteNumbers))</th>\n"
        }
        html += "</tr>\n</thead>\n<tbody>\n"
        for row in rows {
            html += "<tr>\n"
            for (idx, cell) in row.enumerated() {
                let align = idx < alignments.count ? alignments[idx] : "left"
                html += "<td style=\"text-align:\(align)\">\(formatInline(cell, footnoteNumbers: footnoteNumbers))</td>\n"
            }
            html += "</tr>\n"
        }
        html += "</tbody>\n</table>"
        return html
    }

    // MARK: - Formatage inline

    private static func formatInline(_ raw: String, footnoteNumbers: [String: Int]) -> String {
        var protectedTokens: [String] = []

        func protect(_ htmlSnippet: String) -> String {
            let token = "\u{E000}TOK\(protectedTokens.count)\u{E001}"
            protectedTokens.append(htmlSnippet)
            return token
        }

        // 1. Protéger les spans de code inline (`...` ou ``...``) et les caractères échappés (\|, \*, \\, etc.)
        let tokenizedBuffer = NSMutableString()
        let nsRaw = raw as NSString
        let length = nsRaw.length
        var idx = 0
        var inCode = false
        var codeFenceLen = 0
        let codeBuffer = NSMutableString()

        while idx < length {
            let ch = nsRaw.character(at: idx)

            if ch == 96 { // '`'
                var run = 1
                while idx + run < length && nsRaw.character(at: idx + run) == 96 {
                    run += 1
                }
                if !inCode {
                    let remaining = nsRaw.substring(from: idx + run)
                    if remaining.contains(String(repeating: "`", count: run)) {
                        inCode = true
                        codeFenceLen = run
                        codeBuffer.setString("")
                        idx += run
                        continue
                    }
                } else if run == codeFenceLen {
                    inCode = false
                    codeFenceLen = 0
                    tokenizedBuffer.append(protect("<code>\(escapeHTML(codeBuffer as String))</code>"))
                    idx += run
                    continue
                }
            }

            if inCode {
                codeBuffer.appendFormat("%C", ch)
                idx += 1
                continue
            }

            if ch == 92 && idx + 1 < length { // '\'
                let nextCh = nsRaw.character(at: idx + 1)
                if isASCIIPunctuation(nextCh) {
                    let escapedLiteral = escapeHTML(String(format: "%C", nextCh))
                    tokenizedBuffer.append(protect(escapedLiteral))
                    idx += 2
                    continue
                }
            }

            tokenizedBuffer.appendFormat("%C", ch)
            idx += 1
        }

        if inCode {
            tokenizedBuffer.append(String(repeating: "`", count: codeFenceLen))
            tokenizedBuffer.append(codeBuffer as String)
        }

        var working = tokenizedBuffer as String

        // 2. Protéger les liens Markdown [texte](url "titre optionnel")
        let markdownLinkRegex = try! NSRegularExpression(pattern: #"\[([^\]]+)\]\(([^)\s]+)(?:\s+"([^"]*)")?\)"#)
        let nsLink = working as NSString
        let linkMatches = markdownLinkRegex.matches(in: working, range: NSRange(location: 0, length: nsLink.length))
        if !linkMatches.isEmpty {
            let mutable = NSMutableString(string: working)
            for match in linkMatches.reversed() {
                let rawLabel = nsLink.substring(with: match.range(at: 1))
                let rawURL = nsLink.substring(with: match.range(at: 2))
                let titleAttr: String
                if match.range(at: 3).location != NSNotFound {
                    let rawTitle = nsLink.substring(with: match.range(at: 3))
                    titleAttr = " title=\"\(escapeHTML(rawTitle))\""
                } else {
                    titleAttr = ""
                }
                let formattedLabel = formatInlineStyles(escapeHTML(rawLabel))
                let safeHref = sanitizeURL(rawURL)
                mutable.replaceCharacters(in: match.range, with: protect("<a href=\"\(safeHref)\"\(titleAttr)>\(formattedLabel)</a>"))
            }
            working = mutable as String
        }

        // 3. Protéger les liens automatiques entre chevrons <https://...>
        let angleLinkRegex = try! NSRegularExpression(pattern: #"<(https?://[^\s<>]+)>"#, options: [.caseInsensitive])
        let nsAngle = working as NSString
        let angleMatches = angleLinkRegex.matches(in: working, range: NSRange(location: 0, length: nsAngle.length))
        if !angleMatches.isEmpty {
            let mutable = NSMutableString(string: working)
            for match in angleMatches.reversed() {
                let rawURL = nsAngle.substring(with: match.range(at: 1))
                let safeHref = sanitizeURL(rawURL)
                mutable.replaceCharacters(in: match.range, with: protect("<a href=\"\(safeHref)\">\(escapeHTML(rawURL))</a>"))
            }
            working = mutable as String
        }

        // 4. Échapper le HTML restant et détecter les URL brutes
        working = escapeHTML(working)
        working = autolinkPlainURLs(in: working)

        // 5. Appliquer les styles typographiques
        working = formatInlineStyles(working)

        // 6. Convertir les appels de notes de bas de page [^id]
        working = replacingRegex(#"\[\^([^\]]+)\]"#, in: working) { match, ns in
            let id = ns.substring(with: match.range(at: 1))
            let number = footnoteNumbers[id] ?? 0
            let escapedID = escapeHTML(id)
            return "<sup id=\"fnref-\(escapedID)\"><a href=\"#fn-\(escapedID)\">\(number)</a></sup>"
        }

        // 7. Restaurer les jetons protégés
        for (idx, htmlSnippet) in protectedTokens.enumerated() {
            working = working.replacingOccurrences(of: "\u{E000}TOK\(idx)\u{E001}", with: htmlSnippet)
        }

        return working
    }

    private static func isASCIIPunctuation(_ ch: unichar) -> Bool {
        return (ch >= 33 && ch <= 47) ||
               (ch >= 58 && ch <= 64) ||
               (ch >= 91 && ch <= 96) ||
               (ch >= 123 && ch <= 126)
    }

    private static func formatInlineStyles(_ text: String) -> String {
        var result = text
        result = replacingRegex(#"~~([^~\n]+?)~~"#, in: result) { match, ns in
            "<del>\(ns.substring(with: match.range(at: 1)))</del>"
        }
        result = replacingRegex(#"(?<!~)~(?!~|\s)([^~\n]+?)(?<!~|\s)~(?!~)"#, in: result) { match, ns in
            "<u>\(ns.substring(with: match.range(at: 1)))</u>"
        }
        result = replacingRegex(#"(?<!\*|_)(\*\*\*|___)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s)\1(?!\*|_)"#, in: result) { match, ns in
            "<strong><em>\(ns.substring(with: match.range(at: 2)))</em></strong>"
        }
        result = replacingRegex(#"\*\*([^\*\n]+?)\*\*"#, in: result) { match, ns in
            "<strong>\(ns.substring(with: match.range(at: 1)))</strong>"
        }
        result = replacingRegex(#"(?<!\*|_)(\*|_)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s)\1(?!\*|_)"#, in: result) { match, ns in
            "<em>\(ns.substring(with: match.range(at: 2)))</em>"
        }
        result = replacingRegex(#"==([^=\n]+?)=="#, in: result) { match, ns in
            "<mark>\(ns.substring(with: match.range(at: 1)))</mark>"
        }
        return result
    }

    private static func sanitizeURL(_ rawURL: String) -> String {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.hasPrefix("javascript:") || lower.hasPrefix("data:") || lower.hasPrefix("vbscript:") {
            return "#"
        }
        return escapeHTML(trimmed)
    }

    private static func autolinkPlainURLs(in html: String) -> String {
        let pattern = #"(<[^>]+>)|((?:https?://|www\.)[^\s<>"'()]+(?:\([^\s<>"']*\)[^\s<>"'()]*)*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return html
        }

        let nsString = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsString.length))
        guard !matches.isEmpty else { return html }

        var result = html
        let trailingChars = CharacterSet(charactersIn: ".,;:!?»”’")

        for match in matches.reversed() {
            if match.range(at: 1).location != NSNotFound { continue }
            let urlRange = match.range(at: 2)
            guard urlRange.location != NSNotFound else { continue }

            var rawURL = nsString.substring(with: urlRange)
            var trailingPunctuation = ""

            while let lastScalar = rawURL.unicodeScalars.last, trailingChars.contains(lastScalar) {
                trailingPunctuation.insert(Character(lastScalar), at: trailingPunctuation.startIndex)
                rawURL.removeLast()
            }

            guard !rawURL.isEmpty else { continue }

            let href = rawURL.lowercased().hasPrefix("www.") ? "https://\(rawURL)" : rawURL
            let replacement = "<a href=\"\(sanitizeURL(href))\">\(rawURL)</a>\(trailingPunctuation)"
            if let swiftRange = Range(urlRange, in: result) {
                result.replaceSubrange(swiftRange, with: replacement)
            }
        }

        return result
    }

    private static func replacingRegex(
        _ pattern: String,
        in text: String,
        transform: (NSTextCheckingResult, NSString) -> String
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }

        let mutable = NSMutableString(string: text)
        for match in matches.reversed() {
            mutable.replaceCharacters(in: match.range, with: transform(match, ns))
        }
        return mutable as String
    }

    private static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func resolveImageSource(_ rawPath: String, relativeTo sourceFileURL: URL?) -> String {
        if rawPath.hasPrefix("http://") || rawPath.hasPrefix("https://") || rawPath.hasPrefix("data:") {
            return escapeHTML(rawPath)
        }

        let decodedPath = rawPath.removingPercentEncoding ?? rawPath
        let resolvedURL: URL?
        if decodedPath.hasPrefix("/") {
            resolvedURL = URL(fileURLWithPath: decodedPath)
        } else if let baseDir = sourceFileURL?.deletingLastPathComponent() {
            resolvedURL = baseDir.appendingPathComponent(decodedPath)
        } else {
            resolvedURL = nil
        }

        if let resolvedURL, let imageData = try? Data(contentsOf: resolvedURL) {
            let ext = resolvedURL.pathExtension.lowercased()
            let mimeType: String
            switch ext {
            case "png":  mimeType = "image/png"
            case "gif":  mimeType = "image/gif"
            case "webp": mimeType = "image/webp"
            case "svg":  mimeType = "image/svg+xml"
            default:     mimeType = "image/jpeg"
            }
            return "data:\(mimeType);base64,\(imageData.base64EncodedString())"
        }

        return escapeHTML(rawPath)
    }

    private static func wrapInDocumentTemplate(title: String, bodyHTML: String) -> String {
        let escapedTitle = escapeHTML(title)
        return """
        <!DOCTYPE html>
        <html lang="fr">
        <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <title>\(escapedTitle)</title>
        <style>
          :root {
            --accent: #575757;
            --text: #1A1A1C;
            --secondary: #5C5C62;
            --border: rgba(0, 0, 0, 0.14);
            --surface: #F7F6F3;
          }
          * {
            box-sizing: border-box;
          }
          body {
            margin: 0;
            padding: 48px 28px 64px;
            background: #FFFFFF;
            color: var(--text);
            font-family: Arial, "Helvetica Neue", Helvetica, -apple-system, sans-serif;
            font-size: 16px;
            line-height: 1.68;
            -webkit-font-smoothing: antialiased;
          }
          main {
            max-width: 68ch;
            margin: 0 auto;
          }
          h1, h2, h3, h4, h5, h6 {
            line-height: 1.25;
            margin: 1.5em 0 0.55em;
            font-weight: 700;
            color: var(--text);
          }
          h1 { font-size: 40px; margin-top: 0; }
          h2 { font-size: 32px; }
          h3 { font-size: 28px; }
          h4 { font-size: 24px; }
          h5 { font-size: 20px; font-weight: 400; color: var(--secondary); }
          h6 { font-size: 18px; font-weight: 400; color: var(--secondary); }
          p {
            margin: 0 0 1.1em;
          }
          a {
            color: var(--accent);
            text-decoration: underline;
            text-underline-offset: 2px;
          }
          mark {
            background: rgba(255, 240, 77, 0.85);
            color: var(--text);
            padding: 1px 4px;
            border-radius: 3px;
          }
          u { text-underline-offset: 2px; }
          del {
            color: var(--secondary);
          }
          code {
            font-family: "Courier Prime", "IBM Plex Mono", "SF Mono", Menlo, monospace;
            font-size: 0.90em;
            color: var(--accent);
            background: rgba(0, 0, 0, 0.055);
            padding: 2px 5px;
            border-radius: 4px;
          }
          pre {
            background: var(--surface);
            border: 1px solid var(--border);
            border-radius: 6px;
            padding: 14px 16px;
            overflow-x: auto;
            margin: 1.2em 0;
          }
          pre code {
            background: none;
            color: var(--text);
            padding: 0;
            font-size: 0.90em;
          }
          blockquote {
            margin: 1.2em 0;
            padding: 2px 0 2px 16px;
            border-left: 2.5px solid var(--accent);
            color: var(--secondary);
          }
          blockquote blockquote {
            margin: 0.65em 0;
          }
          blockquote p {
            margin: 0 0 0.6em;
          }
          blockquote p:last-child {
            margin-bottom: 0;
          }
          ul, ol {
            margin: 0 0 1.2em;
            padding-left: 1.6em;
          }
          li {
            margin-bottom: 0.35em;
          }
          ul.task-list {
            list-style: none;
            padding-left: 0.35em;
          }
          li > ul, li > ol {
            margin-top: 0.35em;
            margin-bottom: 0.2em;
          }
          li.task-item {
            display: flex;
            align-items: baseline;
            gap: 0.55em;
          }
          li.task-item input[type="checkbox"] {
            accent-color: var(--accent);
            width: 1em;
            height: 1em;
            margin: 0;
            flex-shrink: 0;
            transform: translateY(0.13em);
          }
          li.task-item.is-checked .task-label {
            text-decoration: line-through;
            color: var(--secondary);
          }
          hr {
            border: none;
            border-top: 1px solid var(--accent);
            opacity: 0.65;
            margin: 2em 0;
          }
          table {
            width: 100%;
            border-collapse: collapse;
            margin: 1.4em 0;
            font-size: 0.94em;
          }
          th, td {
            border: 1px solid var(--border);
            padding: 8px 12px;
          }
          th {
            background: rgba(0, 0, 0, 0.05);
            font-weight: 700;
            border-bottom: 1.5px solid var(--accent);
          }
          tbody tr:nth-child(even) {
            background: rgba(0, 0, 0, 0.02);
          }
          figure {
            margin: 1.5em 0;
            text-align: center;
          }
          figure img {
            max-width: 100%;
            height: auto;
            border-radius: 6px;
          }
          figcaption {
            margin-top: 6px;
            font-size: 0.85em;
            color: var(--secondary);
          }
          .footnotes {
            margin-top: 2.5em;
            font-size: 0.88em;
            color: var(--secondary);
          }
          .footnote-backref {
            text-decoration: none;
            margin-left: 4px;
          }
        </style>
        </head>
        <body>
        <main>
        \(bodyHTML)
        </main>
        </body>
        </html>
        """
    }
}
