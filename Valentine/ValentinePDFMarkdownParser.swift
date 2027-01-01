import AppKit
import CoreGraphics

enum ValentinePDFDocumentElement {
    case heading(level: Int, text: String, quoteDepth: Int = 0)
    case paragraph(text: String, quoteDepth: Int = 0)
    case summaryHeading(text: String, quoteDepth: Int = 0)
    case definitionItem(term: String, definitions: [String], quoteDepth: Int = 0)
    case taskItem(indentLevel: Int, isChecked: Bool, text: String, quoteDepth: Int = 0)
    case bulletItem(indentLevel: Int, text: String, quoteDepth: Int = 0)
    case numberedItem(indentLevel: Int, marker: String, text: String, quoteDepth: Int = 0)
    case codeBlock(code: String, quoteDepth: Int = 0)
    case horizontalRule(quoteDepth: Int = 0)
    case table(headers: [String], alignments: [NSTextAlignment], rows: [[String]], quoteDepth: Int = 0)
    case image(url: URL, caption: String)
    case footnotesSection(items: [(number: Int, text: String)])
}

final class ValentinePDFPageCursor {
    let context: CGContext
    let mediaBox: CGRect
    let topY: CGFloat
    let bottomY: CGFloat
    var y: CGFloat
    var hasOpenPage = false

    init(context: CGContext, mediaBox: CGRect, topY: CGFloat, bottomY: CGFloat) {
        self.context = context
        self.mediaBox = mediaBox
        self.topY = topY
        self.bottomY = bottomY
        self.y = topY
    }

    func beginNewPage() {
        if hasOpenPage {
            context.endPDFPage()
        }
        context.beginPDFPage(nil)
        hasOpenPage = true
        context.saveGState()
        context.setFillColor(NSColor.white.cgColor)
        context.fill(mediaBox)
        context.restoreGState()
        y = topY
    }

    func ensureVerticalSpace(_ neededHeight: CGFloat) {
        if !hasOpenPage {
            beginNewPage()
            return
        }
        if y - neededHeight < bottomY && y < topY {
            beginNewPage()
        }
    }
}

enum ValentinePDFMarkdownParser {
    private static let headingRegex = try! NSRegularExpression(pattern: #"^(#{1,6})[ \t]+(.*)$"#)
    private static let hrRegex = try! NSRegularExpression(pattern: #"^[ \t]*(?:-(?:\s*-){3,}|([*_])(?:\s*\1){2,})[ \t]*$"#)
    private static let taskRegex = try! NSRegularExpression(pattern: #"^([ \t]*)[-*+][ \t]+\[([ xX])\][ \t]+(.*)$"#)
    private static let bulletRegex = try! NSRegularExpression(pattern: #"^([ \t]*)[-*+][ \t]+(.*)$"#)
    private static let numberedRegex = try! NSRegularExpression(pattern: #"^([ \t]*)(\d+\.)[ \t]+(.*)$"#)
    private static let blockquoteLineRegex = try! NSRegularExpression(pattern: #"^[ \t]*((?:>[ \t]*)+)(.*)$"#)
    private static let definitionLineRegex = try! NSRegularExpression(pattern: #"^:[ \t]+(.*)$"#)
    private static let footnoteDefRegex = try! NSRegularExpression(pattern: #"^\[\^([^\]]+)\]:[ \t]*(.*)$"#)
    private static let footnoteRefRegex = try! NSRegularExpression(pattern: #"\[\^([^\]]+)\](?!:)"#)
    private static let imageLineRegex = try! NSRegularExpression(pattern: #"^[ \t]*!\[([^\]]*)\]\(([^)\s]+)(?:\s+"([^"]*)")?\)[ \t]*$"#)
    private static let separatorCellRegex = try! NSRegularExpression(pattern: #"^:?-{3,}:?$"#)
    private static let summaryLineRegex = try! NSRegularExpression(
        pattern: #"^[ \t]*<summary\b[^>]*>([\s\S]*?)</summary>[ \t]*$"#,
        options: [.caseInsensitive]
    )
    private static let htmlBlockContainerTagRegex = try! NSRegularExpression(
        pattern: #"^[ \t]*</?(?:details|div|section|aside|figure|figcaption)\b[^>]*>[ \t]*$"#,
        options: [.caseInsensitive]
    )

    static func parseElements(
        from markdown: String,
        sourceFileURL: URL?
    ) -> (elements: [ValentinePDFDocumentElement], footnoteNumbers: [String: Int]) {
        let cleaned = stripCommentsOutsideAllFences(in: markdown)
        let rawLines = cleaned.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        let lines = replaceGuillemetsOutsideCode(in: rawLines)

        // Extraction des définitions de notes de bas de page (y compris multi-lignes indentées)
        var definedOrder: [String] = []
        var footnoteDefinitions: [String: String] = [:]
        var bodyLines: [String] = []

        var fenceChar: Character?
        var fenceLen = 0
        var lineIndex = 0
        while lineIndex < lines.count {
            let line = lines[lineIndex]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if let fence = parseFenceOpener(trimmed) {
                if let activeChar = fenceChar {
                    if fence.char == activeChar && fence.length >= fenceLen && fence.info.isEmpty {
                        fenceChar = nil
                        fenceLen = 0
                    }
                } else {
                    fenceChar = fence.char
                    fenceLen = fence.length
                }
                bodyLines.append(line)
                lineIndex += 1
                continue
            }

            if fenceChar == nil,
               let fnMatch = footnoteDefRegex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
                let ns = line as NSString
                let id = ns.substring(with: fnMatch.range(at: 1))
                var parts: [String] = [ns.substring(with: fnMatch.range(at: 2))]
                lineIndex += 1

                while lineIndex < lines.count {
                    let nextLine = lines[lineIndex]
                    if nextLine.hasPrefix("  ") || nextLine.hasPrefix("\t") {
                        parts.append(nextLine.trimmingCharacters(in: .whitespaces))
                        lineIndex += 1
                    } else if nextLine.trimmingCharacters(in: .whitespaces).isEmpty,
                              lineIndex + 1 < lines.count,
                              (lines[lineIndex + 1].hasPrefix("  ") || lines[lineIndex + 1].hasPrefix("\t")) {
                        parts.append("")
                        lineIndex += 1
                    } else {
                        break
                    }
                }

                if footnoteDefinitions[id] == nil {
                    definedOrder.append(id)
                }
                footnoteDefinitions[id] = parts.joined(separator: " ").trimmingCharacters(in: .whitespaces)
                continue
            }

            bodyLines.append(line)
            lineIndex += 1
        }

        var elements = parseBlockElements(
            from: bodyLines,
            quoteDepth: 0,
            sourceFileURL: sourceFileURL
        )

        let fullText = bodyLines.joined(separator: "\n")
        let fullNS = fullText as NSString
        var orderedFootnoteIDs: [String] = []
        var seenFootnoteIDs = Set<String>()

        if fullText.contains("[^") {
            footnoteRefRegex.enumerateMatches(in: fullText, range: NSRange(location: 0, length: fullNS.length)) { match, _, _ in
                guard let match else { return }
                let id = fullNS.substring(with: match.range(at: 1))
                if seenFootnoteIDs.insert(id).inserted {
                    orderedFootnoteIDs.append(id)
                }
            }
        }
        for id in definedOrder where seenFootnoteIDs.insert(id).inserted {
            orderedFootnoteIDs.append(id)
        }

        var footnoteNumbers: [String: Int] = [:]
        footnoteNumbers.reserveCapacity(orderedFootnoteIDs.count)
        for (idx, id) in orderedFootnoteIDs.enumerated() {
            footnoteNumbers[id] = idx + 1
        }

        if !orderedFootnoteIDs.isEmpty {
            let items: [(number: Int, text: String)] = orderedFootnoteIDs.enumerated().map { idx, id in
                (number: idx + 1, text: footnoteDefinitions[id] ?? "")
            }
            elements.append(.footnotesSection(items: items))
        }

        return (elements, footnoteNumbers)
    }

    private static func replaceGuillemetsOutsideCode(in lines: [String]) -> [String] {
        var fenceChar: Character?
        var fenceLen = 0
        var result: [String] = []
        result.reserveCapacity(lines.count)

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let fence = parseFenceOpener(trimmed) {
                if let active = fenceChar {
                    if fence.char == active && fence.length >= fenceLen && fence.info.isEmpty {
                        fenceChar = nil
                        fenceLen = 0
                    }
                } else {
                    fenceChar = fence.char
                    fenceLen = fence.length
                }
                result.append(line)
                continue
            }

            if fenceChar != nil {
                result.append(line)
            } else {
                result.append(
                    line
                        .replacingOccurrences(of: "<<", with: "«")
                        .replacingOccurrences(of: ">>", with: "»")
                )
            }
        }
        return result
    }

    private static func parseBlockElements(
        from bodyLines: [String],
        quoteDepth: Int,
        sourceFileURL: URL?
    ) -> [ValentinePDFDocumentElement] {
        var elements: [ValentinePDFDocumentElement] = []
        var index = 0

        while index < bodyLines.count {
            let line = bodyLines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let nsLine = line as NSString
            let lineRange = NSRange(location: 0, length: nsLine.length)

            if trimmed.isEmpty {
                index += 1
                continue
            }

            // Commentaires HTML <!-- ... -->
            if trimmed.hasPrefix("<!--") {
                if trimmed.contains("-->") {
                    index += 1
                    continue
                }
                index += 1
                while index < bodyLines.count {
                    if bodyLines[index].contains("-->") {
                        index += 1
                        break
                    }
                    index += 1
                }
                continue
            }

            // Balise <summary>...</summary>
            if let sumMatch = summaryLineRegex.firstMatch(in: line, range: lineRange) {
                let sumTitle = nsLine.substring(with: sumMatch.range(at: 1)).trimmingCharacters(in: .whitespaces)
                if !sumTitle.isEmpty {
                    elements.append(.summaryHeading(text: sumTitle, quoteDepth: quoteDepth))
                }
                index += 1
                continue
            }

            // Balises HTML conteneurs isolées (<details>, </details>, <div>, </div>, etc.)
            if htmlBlockContainerTagRegex.firstMatch(in: line, range: lineRange) != nil {
                index += 1
                continue
            }

            // Blocs de code clôturés (``` ou ~~~)
            if let opener = parseFenceOpener(trimmed) {
                var codeLines: [String] = []
                index += 1
                while index < bodyLines.count {
                    let current = bodyLines[index]
                    let curTrimmed = current.trimmingCharacters(in: .whitespaces)
                    if let closer = parseFenceOpener(curTrimmed),
                       closer.char == opener.char,
                       closer.length >= opener.length,
                       closer.info.isEmpty {
                        index += 1
                        break
                    }
                    codeLines.append(current)
                    index += 1
                }
                elements.append(.codeBlock(code: codeLines.joined(separator: "\n"), quoteDepth: quoteDepth))
                continue
            }

            // Tableaux Markdown
            if index + 1 < bodyLines.count,
               let alignments = parseTableSeparator(bodyLines[index + 1]),
               let headerCells = parseTableRow(line, expectedColumns: alignments.count) {
                var bodyRows: [[String]] = []
                index += 2
                while index < bodyLines.count {
                    let candidate = bodyLines[index]
                    let candTrimmed = candidate.trimmingCharacters(in: .whitespaces)
                    guard !candTrimmed.isEmpty,
                          candTrimmed.contains("|"),
                          let cells = parseTableRow(candidate, expectedColumns: alignments.count) else {
                        break
                    }
                    bodyRows.append(cells)
                    index += 1
                }
                elements.append(.table(headers: headerCells, alignments: alignments, rows: bodyRows, quoteDepth: quoteDepth))
                continue
            }

            // Images autonomes
            if let imgMatch = imageLineRegex.firstMatch(in: line, range: lineRange) {
                let alt = nsLine.substring(with: imgMatch.range(at: 1))
                let rawPath = nsLine.substring(with: imgMatch.range(at: 2))
                if let resolvedURL = resolveImageURL(rawPath, relativeTo: sourceFileURL) {
                    elements.append(.image(url: resolvedURL, caption: alt))
                }
                index += 1
                continue
            }

            // Filets horizontaux
            if hrRegex.firstMatch(in: line, range: lineRange) != nil {
                elements.append(.horizontalRule(quoteDepth: quoteDepth))
                index += 1
                continue
            }

            // Titres
            if let hMatch = headingRegex.firstMatch(in: line, range: lineRange) {
                let level = hMatch.range(at: 1).length
                let titleRaw = nsLine.substring(with: hMatch.range(at: 2))
                elements.append(.heading(level: level, text: titleRaw, quoteDepth: quoteDepth))
                index += 1
                continue
            }

            // Citations récursives (>, >>, >>>)
            if blockquoteLineRegex.firstMatch(in: line, range: lineRange) != nil {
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
                let nestedElements = parseBlockElements(
                    from: quoteLines,
                    quoteDepth: quoteDepth + 1,
                    sourceFileURL: sourceFileURL
                )
                elements.append(contentsOf: nestedElements)
                continue
            }

            // Listes de définitions (Terme suivi de `: Définition`)
            if isDefinitionStart(at: index, in: bodyLines) {
                let termRaw = bodyLines[index].trimmingCharacters(in: .whitespaces)
                var defs: [String] = []
                index += 1
                while index < bodyLines.count {
                    let cand = bodyLines[index]
                    let nsCand = cand as NSString
                    guard let defMatch = definitionLineRegex.firstMatch(in: cand, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    defs.append(nsCand.substring(with: defMatch.range(at: 1)))
                    index += 1
                }
                elements.append(.definitionItem(term: termRaw, definitions: defs, quoteDepth: quoteDepth))
                continue
            }

            // Listes de tâches
            if taskRegex.firstMatch(in: line, range: lineRange) != nil {
                while index < bodyLines.count {
                    let cand = bodyLines[index]
                    let nsCand = cand as NSString
                    guard let tMatch = taskRegex.firstMatch(in: cand, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    let level = computeIndentLevel(from: nsCand.substring(with: tMatch.range(at: 1)))
                    let state = nsCand.substring(with: tMatch.range(at: 2))
                    let body = nsCand.substring(with: tMatch.range(at: 3))
                    elements.append(.taskItem(indentLevel: level, isChecked: state == "x" || state == "X", text: body, quoteDepth: quoteDepth))
                    index += 1
                }
                continue
            }

            // Listes à puces
            if bulletRegex.firstMatch(in: line, range: lineRange) != nil {
                while index < bodyLines.count {
                    let cand = bodyLines[index]
                    let nsCand = cand as NSString
                    guard let bMatch = bulletRegex.firstMatch(in: cand, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    let level = computeIndentLevel(from: nsCand.substring(with: bMatch.range(at: 1)))
                    let body = nsCand.substring(with: bMatch.range(at: 2))
                    elements.append(.bulletItem(indentLevel: level, text: body, quoteDepth: quoteDepth))
                    index += 1
                }
                continue
            }

            // Listes numérotées
            if numberedRegex.firstMatch(in: line, range: lineRange) != nil {
                while index < bodyLines.count {
                    let cand = bodyLines[index]
                    let nsCand = cand as NSString
                    guard let nMatch = numberedRegex.firstMatch(in: cand, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    let level = computeIndentLevel(from: nsCand.substring(with: nMatch.range(at: 1)))
                    let marker = nsCand.substring(with: nMatch.range(at: 2))
                    let body = nsCand.substring(with: nMatch.range(at: 3))
                    elements.append(.numberedItem(indentLevel: level, marker: marker, text: body, quoteDepth: quoteDepth))
                    index += 1
                }
                continue
            }

            // Paragraphes standard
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
            if !paragraphLines.isEmpty {
                elements.append(.paragraph(text: paragraphLines.joined(separator: "\n"), quoteDepth: quoteDepth))
            }
        }

        return elements
    }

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

    private static func parseFenceOpener(_ trimmedLine: String) -> (char: Character, length: Int, info: String)? {
        guard let first = trimmedLine.first, first == "`" || first == "~" else { return nil }
        var count = 0
        for ch in trimmedLine {
            if ch == first { count += 1 } else { break }
        }
        guard count >= 3 else { return nil }
        let info = String(trimmedLine.dropFirst(count)).trimmingCharacters(in: .whitespaces)
        if first == "`" && info.contains("`") { return nil }
        return (first, count, info)
    }

    private static func stripCommentsOutsideAllFences(in markdown: String) -> String {
        let codeRanges = CodeBlockRenderer.findCodeBlockRanges(in: markdown)
        let commentRegex = try! NSRegularExpression(pattern: #"%%[\s\S]*?%%"#)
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

    private static func isDefinitionStart(at index: Int, in lines: [String]) -> Bool {
        guard index + 1 < lines.count else { return false }
        let termTrimmed = lines[index].trimmingCharacters(in: .whitespaces)
        guard !termTrimmed.isEmpty,
              !termTrimmed.hasPrefix(":"),
              !termTrimmed.hasPrefix("#"),
              !termTrimmed.hasPrefix(">"),
              !termTrimmed.hasPrefix("```"),
              !termTrimmed.hasPrefix("~~~") else {
            return false
        }
        let nextLine = lines[index + 1]
        let nsNext = nextLine as NSString
        return definitionLineRegex.firstMatch(in: nextLine, range: NSRange(location: 0, length: nsNext.length)) != nil
    }

    private static func computeIndentLevel(from rawIndent: String) -> Int {
        let columns = rawIndent.reduce(0) { $0 + ($1 == "\t" ? 2 : 1) }
        return max(0, columns / 2)
    }

    private static func startsSpecialBlock(_ line: String, nextLine: String?) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if parseFenceOpener(trimmed) != nil || trimmed.hasPrefix("<!--") { return true }
        let ns = line as NSString
        let range = NSRange(location: 0, length: ns.length)
        if headingRegex.firstMatch(in: line, range: range) != nil { return true }
        if hrRegex.firstMatch(in: line, range: range) != nil { return true }
        if taskRegex.firstMatch(in: line, range: range) != nil { return true }
        if bulletRegex.firstMatch(in: line, range: range) != nil { return true }
        if numberedRegex.firstMatch(in: line, range: range) != nil { return true }
        if blockquoteLineRegex.firstMatch(in: line, range: range) != nil { return true }
        if imageLineRegex.firstMatch(in: line, range: range) != nil { return true }
        if summaryLineRegex.firstMatch(in: line, range: range) != nil { return true }
        if htmlBlockContainerTagRegex.firstMatch(in: line, range: range) != nil { return true }
        if let nextLine {
            let nsNext = nextLine as NSString
            if definitionLineRegex.firstMatch(in: nextLine, range: NSRange(location: 0, length: nsNext.length)) != nil {
                return true
            }
            if let sep = parseTableSeparator(nextLine), parseTableRow(line, expectedColumns: sep.count) != nil {
                return true
            }
        }
        return false
    }

    private static func parseTableSeparator(_ line: String) -> [NSTextAlignment]? {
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
            if cell.hasPrefix(":") && cell.hasSuffix(":") { return .center }
            if cell.hasSuffix(":") { return .right }
            return .left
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

    private static func resolveImageURL(_ rawPath: String, relativeTo sourceFileURL: URL?) -> URL? {
        let decodedPath = rawPath.removingPercentEncoding ?? rawPath
        if decodedPath.hasPrefix("/") {
            return URL(fileURLWithPath: decodedPath)
        }
        if let baseDir = sourceFileURL?.deletingLastPathComponent() {
            return baseDir.appendingPathComponent(decodedPath)
        }
        return nil
    }
}

