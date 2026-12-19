import Foundation

struct ValentineDocumentTag: Identifiable, Equatable {
    let id: String          // Nom normalisé en minuscules, ex. "projet/v1.4"
    let displayName: String // Texte exact avec '#', ex. "#projet/v1.4"
    let ranges: [NSRange]   // Toutes les occurrences dans le document

    var count: Int { ranges.count }
}

enum ValentineTagExtractor {
    private static let inlineTagRegex = try! NSRegularExpression(
        pattern: #"(?:^|(?<=[\s(\[«]))#(?:[\p{L}\p{N}_-]*\p{L}[\p{L}\p{N}_-]*(?:/[\p{L}\p{N}_-]+)*|\d{1,4}(?:/\d{1,4})+)"#
    )
    private static let inlineCodeRegex = try! NSRegularExpression(
        pattern: #"(?<!`|\\)`([^`\n]+)`(?!`)"#,
        options: [.anchorsMatchLines]
    )
    private static let linkRegex = try! NSRegularExpression(
        pattern: #"(?<!!|\\)(\[)([^\]]+)(\]\()([^)\s]+)(\))"#,
        options: [.anchorsMatchLines]
    )
    private static let headingRegex = try! NSRegularExpression(
        pattern: #"^[ \t]*(?:>[ \t]*)*#{1,6}[ \t]+.*$"#,
        options: [.anchorsMatchLines]
    )

    static func extractTags(from text: String) -> [ValentineDocumentTag] {
        let nsText = text as NSString
        let fullLength = nsText.length
        guard fullLength > 0, text.contains("#") else { return [] }

        let fullRange = NSRange(location: 0, length: fullLength)
        var excludedRanges = CodeBlockRenderer.findCodeBlockRanges(in: text)

        inlineCodeRegex.enumerateMatches(in: text, range: fullRange) { match, _, _ in
            if let match { excludedRanges.append(match.range) }
        }
        linkRegex.enumerateMatches(in: text, range: fullRange) { match, _, _ in
            if let match { excludedRanges.append(match.range) }
        }
        headingRegex.enumerateMatches(in: text, range: fullRange) { match, _, _ in
            if let match { excludedRanges.append(match.range) }
        }

        var order: [String] = []
        var displayByKey: [String: String] = [:]
        var rangesByKey: [String: [NSRange]] = [:]

        inlineTagRegex.enumerateMatches(in: text, range: fullRange) { match, _, _ in
            guard let match else { return }
            let range = match.range
            let isExcluded = excludedRanges.contains { NSIntersectionRange($0, range).length > 0 }
            guard !isExcluded else { return }

            let rawTag = nsText.substring(with: range)
            let key = rawTag.dropFirst().lowercased()

            if displayByKey[key] == nil {
                order.append(key)
                displayByKey[key] = rawTag
            }
            rangesByKey[key, default: []].append(range)
        }

        return order
            .map { key in
                ValentineDocumentTag(
                    id: key,
                    displayName: displayByKey[key] ?? "#\(key)",
                    ranges: rangesByKey[key] ?? []
                )
            }
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.id.localizedStandardCompare(rhs.id) == .orderedAscending
            }
    }
}
