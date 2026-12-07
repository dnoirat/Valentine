import AppKit
import CoreGraphics

enum ValentinePDFDocumentElement {
    case heading(level: Int, text: String)
    case paragraph(text: String)
    case blockquote(text: String)
    case taskItem(indentLevel: Int, isChecked: Bool, text: String)
    case bulletItem(indentLevel: Int, text: String)
    case numberedItem(indentLevel: Int, marker: String, text: String)
    case codeBlock(code: String)
    case horizontalRule
    case table(headers: [String], alignments: [NSTextAlignment], rows: [[String]])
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
    private static let hrRegex = try! NSRegularExpression(pattern: #"^[ \t]*([-*_])(?:\s*\1){2,}[ \t]*$"#)
    private static let taskRegex = try! NSRegularExpression(pattern: #"^([ \t]*)[-*+][ \t]+\[([ xX])\][ \t]+(.*)$"#)
    private static let bulletRegex = try! NSRegularExpression(pattern: #"^([ \t]*)[-*+][ \t]+(.*)$"#)
    private static let numberedRegex = try! NSRegularExpression(pattern: #"^([ \t]*)(\d+\.)[ \t]+(.*)$"#)
    private static let blockquoteRegex = try! NSRegularExpression(pattern: #"^[ \t]*>[ \t]+(.*)$"#)
    private static let footnoteDefRegex = try! NSRegularExpression(pattern: #"^\[\^([^\]]+)\]:[ \t]*(.*)$"#)
    private static let footnoteRefRegex = try! NSRegularExpression(pattern: #"\[\^([^\]]+)\]"#)
    private static let imageLineRegex = try! NSRegularExpression(pattern: #"^[ \t]*!\[([^\]]*)\]\(([^)\s]+)(?:\s+"([^"]*)")?\)[ \t]*$"#)
    private static let separatorCellRegex = try! NSRegularExpression(pattern: #"^:?-{3,}:?$"#)

    static func parseElements(
        from markdown: String,
        sourceFileURL: URL?
    ) -> (elements: [ValentinePDFDocumentElement], footnoteNumbers: [String: Int]) {
        let cleaned = ValentineMarkdownHTMLConverter.stripCommentsOutsideCode(in: markdown)
            .replacingOccurrences(of: "<<", with: "«")
            .replacingOccurrences(of: ">>", with: "»")
        let lines = cleaned.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")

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

            if trimmed.hasPrefix("```") {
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
                elements.append(.codeBlock(code: codeLines.joined(separator: "\n")))
                continue
            }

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
                elements.append(.table(headers: headerCells, alignments: alignments, rows: bodyRows))
                continue
            }

            if let imgMatch = imageLineRegex.firstMatch(in: line, range: lineRange) {
                let alt = nsLine.substring(with: imgMatch.range(at: 1))
                let rawPath = nsLine.substring(with: imgMatch.range(at: 2))
                if let resolvedURL = resolveImageURL(rawPath, relativeTo: sourceFileURL) {
                    elements.append(.image(url: resolvedURL, caption: alt))
                }
                index += 1
                continue
            }

            if hrRegex.firstMatch(in: line, range: lineRange) != nil {
                elements.append(.horizontalRule)
                index += 1
                continue
            }

            if let hMatch = headingRegex.firstMatch(in: line, range: lineRange) {
                let level = hMatch.range(at: 1).length
                let titleRaw = nsLine.substring(with: hMatch.range(at: 2))
                elements.append(.heading(level: level, text: titleRaw))
                index += 1
                continue
            }

            if blockquoteRegex.firstMatch(in: line, range: lineRange) != nil {
                var quoteLines: [String] = []
                while index < bodyLines.count {
                    let cand = bodyLines[index]
                    let nsCand = cand as NSString
                    guard let qMatch = blockquoteRegex.firstMatch(in: cand, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    quoteLines.append(nsCand.substring(with: qMatch.range(at: 1)))
                    index += 1
                }
                elements.append(.blockquote(text: quoteLines.joined(separator: " ")))
                continue
            }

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
                    elements.append(.taskItem(indentLevel: level, isChecked: state == "x" || state == "X", text: body))
                    index += 1
                }
                continue
            }

            if bulletRegex.firstMatch(in: line, range: lineRange) != nil {
                while index < bodyLines.count {
                    let cand = bodyLines[index]
                    let nsCand = cand as NSString
                    guard let bMatch = bulletRegex.firstMatch(in: cand, range: NSRange(location: 0, length: nsCand.length)) else {
                        break
                    }
                    let level = computeIndentLevel(from: nsCand.substring(with: bMatch.range(at: 1)))
                    let body = nsCand.substring(with: bMatch.range(at: 2))
                    elements.append(.bulletItem(indentLevel: level, text: body))
                    index += 1
                }
                continue
            }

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
                    elements.append(.numberedItem(indentLevel: level, marker: marker, text: body))
                    index += 1
                }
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
            elements.append(.paragraph(text: paragraphLines.joined(separator: "\n")))
        }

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

    private static func computeIndentLevel(from rawIndent: String) -> Int {
        let columns = rawIndent.reduce(0) { $0 + ($1 == "\t" ? 2 : 1) }
        return max(0, columns / 2)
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
        var trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("|") else { return nil }
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        let cells = trimmed.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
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
