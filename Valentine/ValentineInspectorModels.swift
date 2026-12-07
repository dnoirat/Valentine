import Foundation

enum ValentineRightInspectorTab: String, CaseIterable, Identifiable {
    case outline
    case statistics
    case goals

    var id: String { rawValue }

    var title: String {
        switch self {
        case .outline:    return "Table des matières"
        case .statistics: return "Statistiques"
        case .goals:      return "Objectifs"
        }
    }

    var systemImage: String {
        switch self {
        case .outline:    return "list.bullet.indent"
        case .statistics: return "chart.bar"
        case .goals:      return "target"
        }
    }
}

enum ValentineGoalUnit: String, CaseIterable, Identifiable {
    case words
    case characters

    var id: String { rawValue }

    var label: String {
        switch self {
        case .words:      return "Mots"
        case .characters: return "Signes"
        }
    }

    var unitSingular: String {
        switch self {
        case .words:      return "mot"
        case .characters: return "signe"
        }
    }

    var unitPlural: String {
        switch self {
        case .words:      return "mots"
        case .characters: return "signes"
        }
    }

    var stepAmount: Int {
        switch self {
        case .words:      return 100
        case .characters: return 500
        }
    }

    var quickPresets: [Int] {
        switch self {
        case .words:      return [500, 1_000, 2_500, 5_000]
        case .characters: return [1_500, 5_000, 10_000, 20_000]
        }
    }

    var maxTarget: Int {
        switch self {
        case .words:      return 100_000
        case .characters: return 500_000
        }
    }
}

struct ValentineHeadingNode: Identifiable, Equatable {
    let id: String
    let level: Int
    let title: String
    let range: NSRange
    let titleRange: NSRange
    let sectionRange: NSRange
    var children: [ValentineHeadingNode]
}

struct ValentineRepeatedWord: Identifiable, Equatable {
    let id: String
    let displayWord: String
    let count: Int
}

// MARK: - Moteur de statistiques

struct ValentineDocumentStatistics: Equatable {
    let characters: Int
    let words: Int
    let sentences: Int
    let wordsPerSentenceLabel: String
    let lines: Int
    let paragraphs: Int
    let readingTimeLabel: String
    let topRepeatedWords: [ValentineRepeatedWord]

    static let empty = ValentineDocumentStatistics(
        characters: 0,
        words: 0,
        sentences: 0,
        wordsPerSentenceLabel: "0",
        lines: 0,
        paragraphs: 0,
        readingTimeLabel: "0 min",
        topRepeatedWords: []
    )

    private static let averageFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return formatter
    }()

    private static let commentRegex = try! NSRegularExpression(pattern: #"%%[\s\S]*?%%"#)
    private static let imageRegex = try! NSRegularExpression(pattern: #"!\[([^\]]*)\]\([^)\r\n]+\)"#)
    private static let linkRegex = try! NSRegularExpression(pattern: #"(?<!!)\[([^\]]+)\]\([^)\s]+\)"#)
    private static let headingPrefixRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*#{1,6}[ \t]+"#)
    private static let blockquotePrefixRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*>[ \t]?"#)
    private static let listPrefixRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*(?:[-*+]|\d+\.)[ \t]+"#)
    private static let hrLineRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*([-*_])(?:\s*\1){2,}[ \t]*$"#)
    private static let tableSeparatorRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*\|?(?:[ \t]*:?-{3,}:?[ \t]*\|)+[ \t]*$"#)
    private static let inlineMarkersRegex = try! NSRegularExpression(pattern: #"(\*\*\*|___|\*\*|__|~~|==|`)|(?<!~)~(?!~|\s)([^~\n]+?)(?<!~|\s)~(?!~)"#)

    private static let stopWords: Set<String> = [
        // Français
        "les", "des", "une", "dans", "pour", "par", "sur", "avec", "sans", "sous",
        "vers", "chez", "entre", "parmi", "selon", "contre", "malgré", "hors",
        "que", "qui", "quoi", "dont", "où", "quand", "comment", "pourquoi", "combien",
        "est", "sont", "était", "étaient", "être", "avoir", "ont", "avait", "avaient",
        "fait", "faire", "peut", "peuvent", "doit", "doivent", "faut", "va", "vont",
        "mais", "ou", "et", "donc", "or", "ni", "car", "si", "sinon", "puis", "ensuite",
        "alors", "ainsi", "aussi", "encore", "déjà", "toujours", "jamais", "rien",
        "tout", "tous", "toute", "toutes", "autre", "autres", "même", "mêmes",
        "quel", "quelle", "quels", "quelles", "chaque", "quelque", "quelques",
        "plus", "moins", "très", "trop", "peu", "beaucoup", "bien", "mal",
        "pas", "non", "oui", "ici", "là", "ceci", "cela", "ça", "cet", "cette", "ces",
        "mon", "ton", "son", "notre", "votre", "leur", "leurs", "mes", "tes", "ses", "nos", "vos",
        "nous", "vous", "ils", "elles", "elle", "lui", "eux", "moi", "toi", "soi",
        "aux", "du", "au", "en", "ne", "se", "ce", "de", "la", "le", "un",
        // Anglais
        "the", "and", "for", "are", "but", "not", "you", "all", "any", "can", "had",
        "her", "was", "one", "our", "out", "has", "his", "how", "its", "may", "new",
        "now", "old", "see", "two", "way", "who", "did", "get", "let", "put", "say",
        "she", "too", "use", "that", "with", "have", "this", "will", "your", "from",
        "they", "been", "call", "come", "each", "find", "into", "just", "know",
        "like", "long", "look", "make", "many", "more", "most", "much", "must", "only",
        "over", "such", "take", "than", "them", "then", "there", "these", "thing",
        "those", "time", "very", "what", "when", "where", "which", "while", "would", "about"
    ]

    static func compute(from text: String) -> ValentineDocumentStatistics {
        guard !text.isEmpty else { return .empty }

        let cleanedText = stripMarkdownSyntax(from: text)
        let characters = cleanedText.count
        let rawLines = cleanedText.components(separatedBy: .newlines)
        let lines = cleanedText.isEmpty ? 0 : rawLines.count
        let paragraphs = rawLines.reduce(into: 0) { count, line in
            if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                count += 1
            }
        }

        var words = 0
        cleanedText.enumerateSubstrings(
            in: cleanedText.startIndex..<cleanedText.endIndex,
            options: [.byWords, .substringNotRequired]
        ) { _, _, _, _ in
            words += 1
        }

        var sentences = 0
        cleanedText.enumerateSubstrings(
            in: cleanedText.startIndex..<cleanedText.endIndex,
            options: [.bySentences]
        ) { substring, _, _, _ in
            if let substring, !substring.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                sentences += 1
            }
        }
        if words > 0 && sentences == 0 {
            sentences = 1
        }

        let wordsPerSentenceLabel: String
        if sentences > 0 && words > 0 {
            let average = Double(words) / Double(sentences)
            wordsPerSentenceLabel = averageFormatter.string(from: NSNumber(value: average)) ?? "0"
        } else {
            wordsPerSentenceLabel = "0"
        }

        let readingTimeLabel = formatReadingTime(wordCount: words)
        let topRepeatedWords = computeTopRepeatedWords(from: cleanedText)

        return ValentineDocumentStatistics(
            characters: characters,
            words: words,
            sentences: sentences,
            wordsPerSentenceLabel: wordsPerSentenceLabel,
            lines: lines,
            paragraphs: paragraphs,
            readingTimeLabel: readingTimeLabel,
            topRepeatedWords: topRepeatedWords
        )
    }

    private static func computeTopRepeatedWords(from cleanedText: String, limit: Int = 10) -> [ValentineRepeatedWord] {
        guard !cleanedText.isEmpty else { return [] }

        var counts: [String: (display: String, count: Int)] = [:]

        cleanedText.enumerateSubstrings(
            in: cleanedText.startIndex..<cleanedText.endIndex,
            options: [.byWords]
        ) { substring, _, _, _ in
            guard let rawWord = substring else { return }
            let trimmed = rawWord.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            guard trimmed.count >= 3 else { return }
            if trimmed.allSatisfy(\.isNumber) { return }

            let normalized = trimmed.lowercased()
            guard !stopWords.contains(normalized) else { return }

            if let existing = counts[normalized] {
                counts[normalized] = (display: existing.display, count: existing.count + 1)
            } else {
                counts[normalized] = (display: normalized, count: 1)
            }
        }

        return counts
            .filter { $0.value.count >= 2 }
            .sorted { lhs, rhs in
                if lhs.value.count != rhs.value.count {
                    return lhs.value.count > rhs.value.count
                }
                return lhs.key.localizedStandardCompare(rhs.key) == .orderedAscending
            }
            .prefix(limit)
            .map { entry in
                ValentineRepeatedWord(
                    id: entry.key,
                    displayWord: entry.value.display,
                    count: entry.value.count
                )
            }
    }

    private static func stripMarkdownSyntax(from source: String) -> String {
        let mutable = NSMutableString(string: source)

        // 1. Retirer les blocs de code clôturés (``` ... ```)
        let codeBlocks = CodeBlockRenderer.findCodeBlockRanges(in: source)
        for range in codeBlocks.reversed() {
            mutable.replaceCharacters(in: range, with: "")
        }

        func replaceMatches(_ regex: NSRegularExpression, template: String) {
            let fullRange = NSRange(location: 0, length: mutable.length)
            regex.replaceMatches(in: mutable, options: [], range: fullRange, withTemplate: template)
        }

        // 2. Retirer les commentaires Obsidian/Valentine (%% ... %%)
        replaceMatches(commentRegex, template: "")

        // 3. Conserver uniquement la légende des images et le libellé des liens (ignorer les URLs/chemins)
        replaceMatches(imageRegex, template: "$1")
        replaceMatches(linkRegex, template: "$1")

        // 4. Retirer les séparateurs horizontaux et lignes de structure de tableaux
        replaceMatches(hrLineRegex, template: "")
        replaceMatches(tableSeparatorRegex, template: "")

        // 5. Retirer les préfixes de titres, citations et listes
        replaceMatches(headingPrefixRegex, template: "")
        replaceMatches(blockquotePrefixRegex, template: "")
        replaceMatches(listPrefixRegex, template: "")

        // 6. Retirer les marqueurs de formatage inline (y compris ~souligné~)
        replaceMatches(inlineMarkersRegex, template: "$2")

        // 7. Remplacer les barres verticales de tableaux par des espaces pour éviter de coller les mots
        let pipeRange = NSRange(location: 0, length: mutable.length)
        mutable.replaceOccurrences(of: "|", with: " ", options: [], range: pipeRange)

        return (mutable as String).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func formatReadingTime(wordCount: Int) -> String {
        guard wordCount > 0 else { return "0 min" }

        let wordsPerMinute = 225.0
        let totalMinutes = Int(ceil(Double(wordCount) / wordsPerMinute))

        if wordCount < 115 {
            return "< 1 min"
        }
        if totalMinutes < 60 {
            return "\(totalMinutes) min"
        }
        let hours = totalMinutes / 60
        let remainingMinutes = totalMinutes % 60
        if remainingMinutes == 0 {
            return "\(hours) h"
        }
        return String(format: "%d h %02d", hours, remainingMinutes)
    }
}

// MARK: - Parseur de plan Markdown

enum ValentineMarkdownOutlineParser {
    private static let headingRegex = try! NSRegularExpression(
        pattern: #"^(#{1,6})([ \t]+)(.*)$"#,
        options: [.anchorsMatchLines]
    )

    static func parseHeadings(in text: String) -> [ValentineHeadingNode] {
        let nsText = text as NSString
        guard nsText.length > 0 else { return [] }

        let codeBlocks = CodeBlockRenderer.findCodeBlockRanges(in: text)
        let fullRange = NSRange(location: 0, length: nsText.length)
        let matches = headingRegex.matches(in: text, options: [], range: fullRange)

        struct RawMatch {
            let level: Int
            let title: String
            let lineRange: NSRange
            let titleRange: NSRange
        }

        var rawMatches: [RawMatch] = []
        for match in matches {
            let matchRange = match.range
            if codeBlocks.contains(where: { NSIntersectionRange($0, matchRange).length > 0 }) {
                continue
            }

            let level = match.range(at: 1).length
            let rawTitleRange = match.range(at: 3)
            let rawTitle = nsText.substring(with: rawTitleRange)
            let cleanedTitle = cleanHeadingTitle(rawTitle)
            let displayTitle = cleanedTitle.isEmpty ? "Titre sans nom" : cleanedTitle
            let lineRange = nsText.lineRange(for: matchRange)

            rawMatches.append(
                RawMatch(
                    level: level,
                    title: displayTitle,
                    lineRange: lineRange,
                    titleRange: rawTitleRange
                )
            )
        }

        var nodes: [ValentineHeadingNode] = []
        var occurrenceCounter: [String: Int] = [:]

        for i in 0..<rawMatches.count {
            let current = rawMatches[i]
            let sectionStart = current.lineRange.location

            var sectionEnd = nsText.length
            for j in (i + 1)..<rawMatches.count {
                if rawMatches[j].level <= current.level {
                    sectionEnd = rawMatches[j].lineRange.location
                    break
                }
            }

            let signature = "\(current.level):\(current.title)"
            let count = (occurrenceCounter[signature] ?? 0) + 1
            occurrenceCounter[signature] = count

            nodes.append(
                ValentineHeadingNode(
                    id: "h-\(current.level)-\(count)-\(current.title)",
                    level: current.level,
                    title: current.title,
                    range: current.lineRange,
                    titleRange: current.titleRange,
                    sectionRange: NSRange(location: sectionStart, length: max(0, sectionEnd - sectionStart)),
                    children: []
                )
            )
        }

        return nodes
    }

    enum SectionDropPosition {
        case before
        case after
    }

    struct SectionMoveResult {
        let updatedText: String
        let newCaretLocation: Int
    }

    static func movingSection(
        source: ValentineHeadingNode,
        target: ValentineHeadingNode,
        position: SectionDropPosition,
        in text: String
    ) -> SectionMoveResult? {
        guard source.id != target.id else { return nil }

        let nsText = text as NSString
        let srcRange = source.sectionRange
        let tgtRange = target.sectionRange

        guard NSMaxRange(srcRange) <= nsText.length,
              NSMaxRange(tgtRange) <= nsText.length else { return nil }

        // Interdire le dépôt d'un titre à l'intérieur de sa propre sous-arborescence
        if NSIntersectionRange(srcRange, tgtRange).length > 0 {
            return nil
        }

        let rawInsertIndex = (position == .before) ? tgtRange.location : NSMaxRange(tgtRange)
        guard rawInsertIndex != srcRange.location && rawInsertIndex != NSMaxRange(srcRange) else {
            return nil
        }

        var extracted = nsText.substring(with: srcRange)
        let mutable = NSMutableString(string: text)

        if !extracted.hasSuffix("\n") && rawInsertIndex < nsText.length {
            extracted += "\n"
        }

        let titleOffsetInSection = max(0, source.titleRange.location - srcRange.location)
        let newCaretLocation: Int

        if rawInsertIndex > srcRange.location {
            let needsLeadingNewline = (rawInsertIndex == nsText.length) && !text.hasSuffix("\n")
            let payload = needsLeadingNewline ? ("\n" + extracted) : extracted
            mutable.insert(payload, at: rawInsertIndex)
            mutable.deleteCharacters(in: srcRange)

            let finalSectionStart = rawInsertIndex - srcRange.length + (needsLeadingNewline ? 1 : 0)
            newCaretLocation = finalSectionStart + titleOffsetInSection
        } else {
            mutable.deleteCharacters(in: srcRange)
            mutable.insert(extracted, at: rawInsertIndex)
            newCaretLocation = rawInsertIndex + titleOffsetInSection
        }

        return SectionMoveResult(
            updatedText: mutable as String,
            newCaretLocation: newCaretLocation
        )
    }

    static func buildTree(from flatNodes: [ValentineHeadingNode]) -> [ValentineHeadingNode] {
        var index = 0

        func collectChildren(parentLevel: Int) -> [ValentineHeadingNode] {
            var branch: [ValentineHeadingNode] = []

            while index < flatNodes.count {
                let current = flatNodes[index]
                if current.level <= parentLevel {
                    break
                }
                index += 1
                var nodeWithChildren = current
                nodeWithChildren.children = collectChildren(parentLevel: current.level)
                branch.append(nodeWithChildren)
            }

            return branch
        }

        return collectChildren(parentLevel: 0)
    }

    private static func cleanHeadingTitle(_ raw: String) -> String {
        var title = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        while title.hasSuffix("#") {
            let withoutLast = String(title.dropLast())
            if withoutLast.isEmpty || withoutLast.hasSuffix(" ") || withoutLast.hasSuffix("\t") || withoutLast.hasSuffix("#") {
                title = withoutLast.trimmingCharacters(in: .whitespaces)
            } else {
                break
            }
        }

        for marker in ["**", "__", "~~", "==", "`", "*", "_"] {
            title = title.replacingOccurrences(of: marker, with: "")
        }

        return title.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
