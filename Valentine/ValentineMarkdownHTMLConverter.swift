import Foundation

// MARK: - Convertisseur Markdown -> HTML autonome

enum ValentineMarkdownHTMLConverter {
    private static let commentRegex = try! NSRegularExpression(pattern: #"%%[\s\S]*?%%"#)
    private static let headingRegex = try! NSRegularExpression(pattern: #"^(#{1,6})[ \t]+(.*)$"#)
    private static let hrRegex = try! NSRegularExpression(pattern: #"^[ \t]*([-*_])(?:\s*\1){2,}[ \t]*$"#)
    private static let taskRegex = try! NSRegularExpression(pattern: #"^[ \t]*[-*+][ \t]+\[([ xX])\][ \t]+(.*)$"#)
    private static let bulletRegex = try! NSRegularExpression(pattern: #"^[ \t]*[-*+][ \t]+(.*)$"#)
    private static let numberedRegex = try! NSRegularExpression(pattern: #"^[ \t]*\d+\.[ \t]+(.*)$"#)
    private static let blockquoteRegex = try! NSRegularExpression(pattern: #"^[ \t]*>[ \t]+(.*)$"#)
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

            if blockquoteRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) != nil {
                var quoteLines: [String] = []
                while index < bodyLines.count {
                    let candidate = bodyLines[index]
                    let nsCand = candidate as NSString
                    guard let qMatch = blockquoteRegex.firstMatch(in: candidate, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    quoteLines.append(nsCand.substring(with: qMatch.range(at: 1)))
                    index += 1
                }
                let joinedQuote = quoteLines
                    .map { formatInline($0, footnoteNumbers: footnoteNumbers) }
                    .joined(separator: " ")
                htmlBlocks.append("<blockquote><p>\(joinedQuote)</p></blockquote>")
                continue
            }

            if taskRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) != nil {
                var itemsHTML: [String] = []
                while index < bodyLines.count {
                    let candidate = bodyLines[index]
                    let nsCand = candidate as NSString
                    guard let tMatch = taskRegex.firstMatch(in: candidate, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    let state = nsCand.substring(with: tMatch.range(at: 1))
                    let isChecked = (state == "x" || state == "X")
                    let labelHTML = formatInline(nsCand.substring(with: tMatch.range(at: 2)), footnoteNumbers: footnoteNumbers)
                    let checkedAttr = isChecked ? " checked" : ""
                    let itemClass = isChecked ? "task-item is-checked" : "task-item"
                    itemsHTML.append("<li class=\"\(itemClass)\"><input type=\"checkbox\" disabled\(checkedAttr)><span class=\"task-label\">\(labelHTML)</span></li>")
                    index += 1
                }
                htmlBlocks.append("<ul class=\"task-list\">\n\(itemsHTML.joined(separator: "\n"))\n</ul>")
                continue
            }

            if bulletRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) != nil {
                var items: [String] = []
                while index < bodyLines.count {
                    let candidate = bodyLines[index]
                    let nsCand = candidate as NSString
                    guard let bMatch = bulletRegex.firstMatch(in: candidate, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    items.append(formatInline(nsCand.substring(with: bMatch.range(at: 1)), footnoteNumbers: footnoteNumbers))
                    index += 1
                }
                let listHTML = items.map { "<li>\($0)</li>" }.joined(separator: "\n")
                htmlBlocks.append("<ul>\n\(listHTML)\n</ul>")
                continue
            }

            if numberedRegex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) != nil {
                var items: [String] = []
                while index < bodyLines.count {
                    let candidate = bodyLines[index]
                    let nsCand = candidate as NSString
                    guard let nMatch = numberedRegex.firstMatch(in: candidate, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    items.append(formatInline(nsCand.substring(with: nMatch.range(at: 1)), footnoteNumbers: footnoteNumbers))
                    index += 1
                }
                let listHTML = items.map { "<li>\($0)</li>" }.joined(separator: "\n")
                htmlBlocks.append("<ol>\n\(listHTML)\n</ol>")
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
                .joined(separator: " ")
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
        if blockquoteRegex.firstMatch(in: line, range: range) != nil { return true }
        if imageLineRegex.firstMatch(in: line, range: range) != nil { return true }
        if let nextLine, let sep = parseTableSeparator(nextLine), parseTableRow(line, expectedColumns: sep.count) != nil {
            return true
        }
        return false
    }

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
        var trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("|") else { return nil }
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        let cells = trimmed.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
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

    private static func formatInline(_ raw: String, footnoteNumbers: [String: Int]) -> String {
        var codePlaceholders: [String] = []
        let inlineCodeRegex = try! NSRegularExpression(pattern: #"(?<!`)`([^`\n]+)`(?!`)"#)
        var working = raw

        let nsWorking = working as NSString
        let codeMatches = inlineCodeRegex.matches(in: working, range: NSRange(location: 0, length: nsWorking.length))
        if !codeMatches.isEmpty {
            let mutable = NSMutableString(string: working)
            for match in codeMatches.reversed() {
                let inner = nsWorking.substring(with: match.range(at: 1))
                let token = "\u{E000}CODE\(codePlaceholders.count)\u{E001}"
                codePlaceholders.append("<code>\(escapeHTML(inner))</code>")
                mutable.replaceCharacters(in: match.range, with: token)
            }
            working = mutable as String
        }

        working = escapeHTML(working)

        working = replacingRegex(#"(?<!!)\[([^\]]+)\]\(([^)\s]+)\)"#, in: working) { match, ns in
            let label = ns.substring(with: match.range(at: 1))
            let url = ns.substring(with: match.range(at: 2))
            return "<a href=\"\(url)\">\(label)</a>"
        }

        working = replacingRegex(#"\[\^([^\]]+)\]"#, in: working) { match, ns in
            let id = ns.substring(with: match.range(at: 1))
            let displayIndex = footnoteNumbers[id] ?? 1
            return "<sup id=\"fnref-\(id)\"><a href=\"#fn-\(id)\">[\(displayIndex)]</a></sup>"
        }

        working = replacingRegex(#"(?<!\*|_)(\*\*\*|___)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s)\1(?!\*|_)"#, in: working) { match, ns in
            "<strong><em>\(ns.substring(with: match.range(at: 2)))</em></strong>"
        }
        working = replacingRegex(#"\*\*([^\*\n]+?)\*\*"#, in: working) { match, ns in
            "<strong>\(ns.substring(with: match.range(at: 1)))</strong>"
        }
        working = replacingRegex(#"(?<!\*|_)(\*|_)(?!\*|_|\s)([^\*_\n]+?)(?<!\*|_|\s)\1(?!\*|_)"#, in: working) { match, ns in
            "<em>\(ns.substring(with: match.range(at: 2)))</em>"
        }
        working = replacingRegex(#"~~([^~\n]+?)~~"#, in: working) { match, ns in
                    "<del>\(ns.substring(with: match.range(at: 1)))</del>"
        }
        working = replacingRegex(#"~~([^~\n]+?)~~"#, in: working) { match, ns in
                    "<del>\(ns.substring(with: match.range(at: 1)))</del>"
                }
        working = replacingRegex(#"(?<!~)~(?!~|\s)([^~\n]+?)(?<!~|\s)~(?!~)"#, in: working) { match, ns in
                    "<u>\(ns.substring(with: match.range(at: 1)))</u>"
                }
        working = replacingRegex(#"==([^=\n]+?)=="#, in: working) { match, ns in
            "<mark>\(ns.substring(with: match.range(at: 1)))</mark>"
        }

        for (idx, htmlSnippet) in codePlaceholders.enumerated() {
            working = working.replacingOccurrences(of: "\u{E000}CODE\(idx)\u{E001}", with: htmlSnippet)
        }

        return working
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
          blockquote p {
            margin: 0;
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
