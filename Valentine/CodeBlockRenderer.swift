import AppKit
import SwiftUI

extension NSAttributedString.Key {
    static let valentineCodeBlock = NSAttributedString.Key("ValentineCodeBlock")
}

enum CodeBlockRenderer {
    static let backgroundColor = NSColor.labelColor.withAlphaComponent(0.055)
    static let borderWidth: CGFloat = 0.5
    static let verticalPadding: CGFloat = 5
    static let cornerRadius: CGFloat = 6

    private static let codeBlockRegex = try! NSRegularExpression(
        pattern: #"(?m)^```[^\r\n]*\r?\n[\s\S]*?^```[ \t]*(?:\r?\n|\z)"#,
        options: [.anchorsMatchLines]
    )

    /// Repère les plages complètes des blocs de code clôturés (``` ... ```).
    static func findCodeBlockRanges(in text: String) -> [NSRange] {
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        return codeBlockRegex.matches(in: text, options: [], range: fullRange).map(\.range)
    }

    /// Dessine un fond teinté continu avec un filet discret de 0.5 pt sur la colonne de texte.
    static func drawBackgrounds(in textView: NSTextView, dirtyRect: NSRect) {
        guard let textStorage = textView.textStorage,
              let layoutManager = textView.layoutManager else {
            return
        }

        let fullCharRange = NSRange(location: 0, length: textStorage.length)
        guard fullCharRange.length > 0 else { return }

        let origin = textView.textContainerOrigin
        let insetX = origin.x
        let blockWidth = textView.textContainer?.size.width ?? max(0, textView.bounds.width - (insetX * 2))
        let snapshot = ValentineTypographySettings.shared.snapshot
        let fillColor = snapshot.codeFillColor
        let borderColor = snapshot.borderColor

        textView.effectiveAppearance.performAsCurrentDrawingAppearance {
            textStorage.enumerateAttribute(.valentineCodeBlock, in: fullCharRange, options: []) { value, attrRange, _ in
                guard value as? Bool == true else { return }
                if (textStorage.attribute(.valentineFolded, at: attrRange.location, effectiveRange: nil) as? Bool) == true {
                    return
                }

                let glyphRange = layoutManager.glyphRange(forCharacterRange: attrRange, actualCharacterRange: nil)
                guard glyphRange.length > 0 else { return }

                var minY = CGFloat.greatestFiniteMagnitude
                var maxY = -CGFloat.greatestFiniteMagnitude
                var fallbackMinY = CGFloat.greatestFiniteMagnitude
                var fallbackMaxY = -CGFloat.greatestFiniteMagnitude

                layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, _, _ in
                    let topY = lineRect.minY + origin.y
                    let bottomY = lineRect.maxY + origin.y
                    if topY < fallbackMinY { fallbackMinY = topY }
                    if bottomY > fallbackMaxY { fallbackMaxY = bottomY }

                    if lineRect.height > 1.0 {
                        if topY < minY { minY = topY }
                        if bottomY > maxY { maxY = bottomY }
                    }
                }

                if minY >= maxY {
                    minY = fallbackMinY
                    maxY = fallbackMaxY
                }
                guard minY < maxY else { return }

                let rect = NSRect(
                    x: insetX,
                    y: minY - verticalPadding,
                    width: blockWidth,
                    height: (maxY - minY) + (verticalPadding * 2)
                )

                let strokeMargin = ceil(borderWidth) + 2
                guard rect.insetBy(dx: -strokeMargin, dy: -strokeMargin).intersects(dirtyRect) else { return }

                let fillPath = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
                fillColor.setFill()
                fillPath.fill()

                let insetRect = rect.insetBy(dx: borderWidth / 2, dy: borderWidth / 2)
                let innerRadius = max(0, cornerRadius - (borderWidth / 2))
                let strokePath = NSBezierPath(roundedRect: insetRect, xRadius: innerRadius, yRadius: innerRadius)
                strokePath.lineWidth = borderWidth
                borderColor.setStroke()
                strokePath.stroke()
            }
        }
    }
}

// MARK: - Coloration syntaxique des blocs de code

enum CodeSyntaxLanguage {
    case swift
    case python
    case javascript
    case json
    case markup
    case css
    case shell
    case cLike
    case generic

    init(languageHint: String?) {
        let lang = (languageHint ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        switch lang {
        case "swift":
            self = .swift
        case "py", "python", "python3":
            self = .python
        case "js", "jsx", "ts", "tsx", "javascript", "typescript":
            self = .javascript
        case "json", "jsonc":
            self = .json
        case "html", "htm", "xml", "svg":
            self = .markup
        case "css", "scss", "sass":
            self = .css
        case "sh", "bash", "zsh", "fish":
            self = .shell
        case "c", "h", "cpp", "cc", "cxx", "hpp", "rs", "rust", "go", "java", "kt", "kotlin":
            self = .cLike
        default:
            self = .generic
        }
    }
}

struct CodeSyntaxPalette {
    let plainColor: NSColor
    let keywordColor: NSColor
    let keywordFont: NSFont?
    let attributeColor: NSColor
    let stringColor: NSColor
    let commentColor: NSColor
    let docCommentColor: NSColor
    let commentFont: NSFont?
    let numberColor: NSColor
    let typeColor: NSColor
    let callColor: NSColor
    let propertyColor: NSColor

    private static func resolveIsDark(for typography: ValentineTypographySnapshot) -> Bool {
        if let scheme = typography.colorScheme {
            return scheme == .dark
        }
        let appearance = typography.appearance ?? NSApp?.effectiveAppearance
        return appearance?.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    static func palette(for typography: ValentineTypographySnapshot) -> CodeSyntaxPalette {
        let isDark = resolveIsDark(for: typography)
        let boldCodeFont = typography.fontFamily.makeFont(size: typography.fontSize, weight: .bold)
        let italicCodeFont = typography.fontFamily.makeFont(size: typography.fontSize, weight: .regular, italic: true)

        switch typography.backgroundPreset {
        case .system:
            // Palette fidèle à Xcode Default (Light & Dark)
            if isDark {
                return CodeSyntaxPalette(
                    plainColor: NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.92),
                    keywordColor: NSColor(srgbRed: 1.0, green: 0.478, blue: 0.698, alpha: 1.0),       // #FF7AB2
                    keywordFont: boldCodeFont,
                    attributeColor: NSColor(srgbRed: 1.0, green: 0.631, blue: 0.310, alpha: 1.0),     // #FFA14F
                    stringColor: NSColor(srgbRed: 1.0, green: 0.506, blue: 0.439, alpha: 1.0),        // #FF8170
                    commentColor: NSColor(srgbRed: 0.498, green: 0.549, blue: 0.596, alpha: 1.0),     // #7F8C98
                    docCommentColor: NSColor(srgbRed: 0.514, green: 0.753, blue: 0.341, alpha: 1.0),  // #83C057
                    commentFont: italicCodeFont,
                    numberColor: NSColor(srgbRed: 0.816, green: 0.749, blue: 0.412, alpha: 1.0),      // #D0BF69
                    typeColor: NSColor(srgbRed: 0.816, green: 0.659, blue: 1.0, alpha: 1.0),          // #D0A8FF
                    callColor: NSColor(srgbRed: 0.404, green: 0.718, blue: 0.643, alpha: 1.0),        // #67B7A4
                    propertyColor: NSColor(srgbRed: 0.631, green: 0.404, blue: 0.902, alpha: 1.0)     // #A167E6
                )
            } else {
                return CodeSyntaxPalette(
                    plainColor: NSColor(srgbRed: 0.110, green: 0.114, blue: 0.125, alpha: 1.0),       // #1C1D20
                    keywordColor: NSColor(srgbRed: 0.678, green: 0.239, blue: 0.643, alpha: 1.0),     // #AD3DA4
                    keywordFont: boldCodeFont,
                    attributeColor: NSColor(srgbRed: 0.392, green: 0.220, blue: 0.125, alpha: 1.0),   // #643820
                    stringColor: NSColor(srgbRed: 0.820, green: 0.184, blue: 0.106, alpha: 1.0),      // #D12F1B
                    commentColor: NSColor(srgbRed: 0.325, green: 0.396, blue: 0.475, alpha: 1.0),     // #536579
                    docCommentColor: NSColor(srgbRed: 0.137, green: 0.431, blue: 0.145, alpha: 1.0),  // #236E25
                    commentFont: italicCodeFont,
                    numberColor: NSColor(srgbRed: 0.153, green: 0.165, blue: 0.847, alpha: 1.0),      // #272AD8
                    typeColor: NSColor(srgbRed: 0.439, green: 0.239, blue: 0.667, alpha: 1.0),        // #703DAA
                    callColor: NSColor(srgbRed: 0.243, green: 0.502, blue: 0.529, alpha: 1.0),        // #3E8087
                    propertyColor: NSColor(srgbRed: 0.294, green: 0.129, blue: 0.690, alpha: 1.0)     // #4B21B0
                )
            }

        case .valentine:
            return CodeSyntaxPalette(
                plainColor: typography.textColor,
                keywordColor: typography.accentColor,
                keywordFont: boldCodeFont,
                attributeColor: isDark
                    ? NSColor(calibratedRed: 0.92, green: 0.54, blue: 0.48, alpha: 1.0)
                    : NSColor(calibratedRed: 0.62, green: 0.16, blue: 0.24, alpha: 1.0),
                stringColor: isDark
                    ? NSColor(calibratedRed: 0.96, green: 0.68, blue: 0.34, alpha: 1.0)
                    : NSColor(calibratedRed: 0.72, green: 0.34, blue: 0.08, alpha: 1.0),
                commentColor: typography.secondaryTextColor.withAlphaComponent(0.85),
                docCommentColor: typography.secondaryTextColor,
                commentFont: italicCodeFont,
                numberColor: isDark
                    ? NSColor(calibratedRed: 0.45, green: 0.78, blue: 0.92, alpha: 1.0)
                    : NSColor(calibratedRed: 0.14, green: 0.45, blue: 0.65, alpha: 1.0),
                typeColor: isDark
                    ? NSColor(calibratedRed: 0.82, green: 0.62, blue: 0.94, alpha: 1.0)
                    : NSColor(calibratedRed: 0.48, green: 0.22, blue: 0.62, alpha: 1.0),
                callColor: isDark
                    ? NSColor(calibratedRed: 0.42, green: 0.76, blue: 0.68, alpha: 1.0)
                    : NSColor(calibratedRed: 0.12, green: 0.46, blue: 0.42, alpha: 1.0),
                propertyColor: isDark
                    ? NSColor(calibratedRed: 0.64, green: 0.74, blue: 0.96, alpha: 1.0)
                    : NSColor(calibratedRed: 0.24, green: 0.36, blue: 0.64, alpha: 1.0)
            )

        case .macintosh1984:
            return CodeSyntaxPalette(
                plainColor: typography.textColor,
                keywordColor: typography.textColor,
                keywordFont: boldCodeFont,
                attributeColor: typography.textColor.withAlphaComponent(0.82),
                stringColor: typography.textColor.withAlphaComponent(0.75),
                commentColor: typography.secondaryTextColor,
                docCommentColor: typography.secondaryTextColor,
                commentFont: italicCodeFont,
                numberColor: typography.textColor,
                typeColor: typography.textColor.withAlphaComponent(0.86),
                callColor: typography.textColor.withAlphaComponent(0.82),
                propertyColor: typography.textColor.withAlphaComponent(0.82)
            )

        case .dosBlue:
            return CodeSyntaxPalette(
                plainColor: NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0),
                keywordColor: NSColor(calibratedRed: 0.333, green: 1.0, blue: 1.0, alpha: 1.0),
                keywordFont: boldCodeFont,
                attributeColor: NSColor(calibratedRed: 1.0, green: 0.333, blue: 1.0, alpha: 1.0),
                stringColor: NSColor(calibratedRed: 1.0, green: 1.0, blue: 0.333, alpha: 1.0),
                commentColor: NSColor(calibratedRed: 0.667, green: 0.667, blue: 0.667, alpha: 1.0),
                docCommentColor: NSColor(calibratedRed: 0.333, green: 1.0, blue: 0.333, alpha: 1.0),
                commentFont: italicCodeFont,
                numberColor: NSColor(calibratedRed: 0.333, green: 1.0, blue: 0.333, alpha: 1.0),
                typeColor: NSColor(calibratedRed: 1.0, green: 0.333, blue: 1.0, alpha: 1.0),
                callColor: NSColor(calibratedRed: 0.333, green: 1.0, blue: 0.333, alpha: 1.0),
                propertyColor: NSColor(calibratedRed: 0.333, green: 1.0, blue: 1.0, alpha: 0.9)
            )

        case .wordStar:
            return CodeSyntaxPalette(
                plainColor: NSColor(white: 0.76, alpha: 1.0),
                keywordColor: NSColor(white: 1.0, alpha: 1.0),
                keywordFont: boldCodeFont,
                attributeColor: NSColor(white: 0.92, alpha: 1.0),
                stringColor: NSColor(white: 0.90, alpha: 1.0),
                commentColor: NSColor(white: 0.48, alpha: 1.0),
                docCommentColor: NSColor(white: 0.58, alpha: 1.0),
                commentFont: italicCodeFont,
                numberColor: NSColor(white: 0.94, alpha: 1.0),
                typeColor: NSColor(white: 0.88, alpha: 1.0),
                callColor: NSColor(white: 0.84, alpha: 1.0),
                propertyColor: NSColor(white: 0.84, alpha: 1.0)
            )

        case .greenPhosphor:
            return CodeSyntaxPalette(
                plainColor: NSColor(calibratedRed: 0.20, green: 0.95, blue: 0.38, alpha: 1.0),
                keywordColor: NSColor(calibratedRed: 0.65, green: 1.0, blue: 0.72, alpha: 1.0),
                keywordFont: boldCodeFont,
                attributeColor: NSColor(calibratedRed: 0.55, green: 1.0, blue: 0.64, alpha: 1.0),
                stringColor: NSColor(calibratedRed: 0.45, green: 1.0, blue: 0.56, alpha: 1.0),
                commentColor: NSColor(calibratedRed: 0.14, green: 0.62, blue: 0.26, alpha: 1.0),
                docCommentColor: NSColor(calibratedRed: 0.24, green: 0.76, blue: 0.36, alpha: 1.0),
                commentFont: italicCodeFont,
                numberColor: NSColor(calibratedRed: 0.75, green: 1.0, blue: 0.80, alpha: 1.0),
                typeColor: NSColor(calibratedRed: 0.52, green: 1.0, blue: 0.62, alpha: 1.0),
                callColor: NSColor(calibratedRed: 0.40, green: 0.98, blue: 0.52, alpha: 1.0),
                propertyColor: NSColor(calibratedRed: 0.46, green: 0.98, blue: 0.58, alpha: 1.0)
            )

        case .amberTerminal:
            return CodeSyntaxPalette(
                plainColor: NSColor(calibratedRed: 1.0, green: 0.69, blue: 0.0, alpha: 1.0),
                keywordColor: NSColor(calibratedRed: 1.0, green: 0.90, blue: 0.45, alpha: 1.0),
                keywordFont: boldCodeFont,
                attributeColor: NSColor(calibratedRed: 1.0, green: 0.86, blue: 0.38, alpha: 1.0),
                stringColor: NSColor(calibratedRed: 1.0, green: 0.82, blue: 0.28, alpha: 1.0),
                commentColor: NSColor(calibratedRed: 0.68, green: 0.45, blue: 0.0, alpha: 1.0),
                docCommentColor: NSColor(calibratedRed: 0.82, green: 0.56, blue: 0.0, alpha: 1.0),
                commentFont: italicCodeFont,
                numberColor: NSColor(calibratedRed: 1.0, green: 0.94, blue: 0.60, alpha: 1.0),
                typeColor: NSColor(calibratedRed: 1.0, green: 0.85, blue: 0.36, alpha: 1.0),
                callColor: NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.22, alpha: 1.0),
                propertyColor: NSColor(calibratedRed: 1.0, green: 0.80, blue: 0.28, alpha: 1.0)
            )
        }
    }
}

enum CodeSyntaxHighlighter {
    private static let doubleQuotedStringRegex = try! NSRegularExpression(pattern: #""(?:\\.|[^"\\\n])*""#)
    private static let singleQuotedStringRegex = try! NSRegularExpression(pattern: #"'(?:\\.|[^'\\\n])*'"#)
    private static let docLineCommentSlashRegex = try! NSRegularExpression(pattern: #"///[^\n]*"#)
    private static let lineCommentSlashRegex = try! NSRegularExpression(pattern: #"//[^\n]*"#)
    private static let lineCommentHashRegex = try! NSRegularExpression(pattern: #"(?m)(?:^|(?<=\s))#[^\n]*"#)
    private static let docBlockCommentSlashRegex = try! NSRegularExpression(pattern: #"/\*\*[\s\S]*?\*/"#)
    private static let blockCommentSlashRegex = try! NSRegularExpression(pattern: #"/\*[\s\S]*?\*/"#)
    private static let attributeRegex = try! NSRegularExpression(pattern: #"@[A-Za-z_][A-Za-z0-9_]*"#)
    private static let directiveRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*#(?:if|elseif|else|endif|available|unavailable|warning|error|selector|keyPath|colorLiteral|imageLiteral|fileLiteral)\b[^\n]*"#)
    private static let declarationNameRegex = try! NSRegularExpression(pattern: #"\b(?:func|struct|class|enum|protocol|extension|actor|typealias|associatedtype)\s+([A-Za-z_][A-Za-z0-9_]*)"#)
    private static let dotMemberRegex = try! NSRegularExpression(pattern: #"(?<=\.)[A-Za-z_][A-Za-z0-9_]*"#)
    private static let functionCallRegex = try! NSRegularExpression(pattern: #"\b[a-z_][A-Za-z0-9_]*(?=\s*\()"#)
    private static let argumentLabelRegex = try! NSRegularExpression(pattern: #"(?:(?<=[(,\n])[ \t]*)[a-z_][A-Za-z0-9_]*(?=[ \t]*:)"#)
    private static let numberRegex = try! NSRegularExpression(pattern: #"\b(?:0[xXbBoO][0-9a-fA-F_]+|\d+(?:_\d+)*(?:\.\d+(?:_\d+)*)?)\b"#)
    private static let identifierRegex = try! NSRegularExpression(pattern: #"\b[A-Za-z_][A-Za-z0-9_]*\b"#)

    // HTML / XML / SVG
    private static let htmlCommentBlockRegex = try! NSRegularExpression(pattern: #"<!--[\s\S]*?-->"#)
    private static let htmlTagNameRegex = try! NSRegularExpression(pattern: #"(?<=</?)[A-Za-z][A-Za-z0-9:-]*"#)
    private static let htmlAttrNameRegex = try! NSRegularExpression(pattern: #"\b[A-Za-z_:][A-Za-z0-9_.:-]*(?=\s*=)"#)

    // CSS / SCSS / SASS
    private static let cssSelectorRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*[^{}\n/@][^{}\n]*(?=\s*\{)"#)
    private static let cssPropertyRegex = try! NSRegularExpression(pattern: #"(?m)(?:^|[{;])\s*(--[A-Za-z0-9_-]+|[a-z-]+)(?=\s*:)"#)
    private static let cssHexColorRegex = try! NSRegularExpression(pattern: #"#[0-9a-fA-F]{3,8}\b"#)
    private static let cssUnitNumberRegex = try! NSRegularExpression(pattern: #"(?<![A-Za-z0-9_-])-?\d+(?:\.\d+)?(?:px|rem|em|vh|vw|vmin|vmax|pt|pc|cm|mm|in|deg|rad|s|ms|%)?\b"#)

    private static let swiftKeywords: Set<String> = [
        "import", "func", "var", "let", "struct", "class", "enum", "protocol", "extension",
        "if", "else", "guard", "switch", "case", "default", "for", "in", "while", "repeat",
        "return", "break", "continue", "throw", "try", "catch", "async", "await", "actor",
        "private", "fileprivate", "internal", "public", "open", "static", "mutating",
        "override", "init", "deinit", "self", "Self", "super", "true", "false", "nil",
        "where", "some", "any", "inout", "throws", "rethrows", "final", "lazy", "weak",
        "unowned", "typealias", "associatedtype", "subscript", "willSet", "didSet",
        "get", "set", "nonisolated", "sending", "consuming", "borrowing", "as", "is",
        "precedencegroup", "infix", "prefix", "postfix", "operator", "indirect", "required",
        "convenience", "dynamic", "optional"
    ]

    private static let pythonKeywords: Set<String> = [
        "def", "class", "return", "if", "elif", "else", "for", "in", "while", "break",
        "continue", "pass", "import", "from", "as", "try", "except", "finally", "raise",
        "with", "yield", "lambda", "and", "or", "not", "is", "None", "True", "False",
        "async", "await"
    ]

    private static let jsKeywords: Set<String> = [
        "function", "const", "let", "var", "return", "if", "else", "switch", "case", "default",
        "for", "of", "in", "while", "do", "break", "continue", "try", "catch", "finally",
        "throw", "new", "typeof", "instanceof", "async", "await", "import", "export", "from",
        "class", "extends", "true", "false", "null", "undefined"
    ]

    private static let cLikeKeywords: Set<String> = [
        "fn", "func", "def", "let", "mut", "const", "static", "struct", "enum", "impl",
        "trait", "pub", "priv", "return", "if", "else", "for", "while", "loop", "match",
        "switch", "case", "default", "break", "continue", "true", "false", "nil", "null",
        "void", "int", "float", "double", "char", "bool", "unsigned", "signed", "typedef"
    ]

    private static let shellKeywords: Set<String> = [
        "if", "then", "else", "elif", "fi", "for", "in", "do", "done", "while", "until",
        "case", "esac", "function", "local", "export", "readonly", "return", "exit", "echo"
    ]

    static func extractedLanguage(from openLineText: String) -> String? {
        let trimmed = openLineText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") else { return nil }
        let fenceChar = trimmed.first!
        let fencePrefix = trimmed.prefix { $0 == fenceChar }
        guard fencePrefix.count >= 3 else { return nil }
        let rest = trimmed.dropFirst(fencePrefix.count).trimmingCharacters(in: .whitespaces)
        guard !rest.isEmpty else { return nil }
        let token = rest.split(whereSeparator: { $0.isWhitespace || $0 == "{" || $0 == "," }).first
        return token.map(String.init)
    }

    static func highlightBody(
        in textStorage: NSTextStorage,
        text: String,
        bodyRange: NSRange,
        language: CodeSyntaxLanguage,
        palette: CodeSyntaxPalette
    ) {
        guard bodyRange.length > 0, NSMaxRange(bodyRange) <= textStorage.length else { return }

        textStorage.addAttribute(.foregroundColor, value: palette.plainColor, range: bodyRange)

        var coloredRanges = [NSRange]()

        func applyToken(_ color: NSColor, font: NSFont? = nil, to range: NSRange) {
            let clipped = NSIntersectionRange(range, bodyRange)
            guard clipped.length > 0 else { return }
            let overlapsExisting = coloredRanges.contains { NSIntersectionRange($0, clipped).length > 0 }
            guard !overlapsExisting else { return }

            textStorage.addAttribute(.foregroundColor, value: color, range: clipped)
            if let font {
                textStorage.addAttribute(.font, value: font, range: clipped)
            }
            coloredRanges.append(clipped)
        }

        // 1. Commentaires (doc comments /// et /** */ en priorité)
        switch language {
        case .swift, .javascript, .cLike, .css:
            enumerate(docBlockCommentSlashRegex, in: text, range: bodyRange) { match in
                applyToken(palette.docCommentColor, font: palette.commentFont, to: match.range)
            }
            enumerate(blockCommentSlashRegex, in: text, range: bodyRange) { match in
                applyToken(palette.commentColor, font: palette.commentFont, to: match.range)
            }
            if language != .css {
                enumerate(docLineCommentSlashRegex, in: text, range: bodyRange) { match in
                    applyToken(palette.docCommentColor, font: palette.commentFont, to: match.range)
                }
                enumerate(lineCommentSlashRegex, in: text, range: bodyRange) { match in
                    applyToken(palette.commentColor, font: palette.commentFont, to: match.range)
                }
            }
        case .python, .shell:
            enumerate(lineCommentHashRegex, in: text, range: bodyRange) { match in
                applyToken(palette.commentColor, font: palette.commentFont, to: match.range)
            }
        case .markup:
            enumerate(htmlCommentBlockRegex, in: text, range: bodyRange) { match in
                applyToken(palette.commentColor, font: palette.commentFont, to: match.range)
            }
        case .json, .generic:
            break
        }

        // 2. Chaînes de caractères (avec préservation des interpolations \(...) en Swift)
        enumerate(doubleQuotedStringRegex, in: text, range: bodyRange) { match in
            if language == .swift {
                applySwiftStringWithInterpolations(
                    in: text,
                    stringRange: match.range,
                    textStorage: textStorage,
                    palette: palette,
                    applyToken: applyToken
                )
            } else {
                applyToken(palette.stringColor, to: match.range)
            }
        }
        if language != .json {
            enumerate(singleQuotedStringRegex, in: text, range: bodyRange) { match in
                applyToken(palette.stringColor, to: match.range)
            }
        }

        // 3. Attributs, directives, balises HTML et règles CSS
        if language == .swift || language == .python || language == .javascript {
            enumerate(attributeRegex, in: text, range: bodyRange) { match in
                applyToken(palette.attributeColor, to: match.range)
            }
        }
        if language == .swift || language == .cLike {
            enumerate(directiveRegex, in: text, range: bodyRange) { match in
                applyToken(palette.attributeColor, to: match.range)
            }
        }
        if language == .markup {
            enumerate(htmlTagNameRegex, in: text, range: bodyRange) { match in
                applyToken(palette.keywordColor, font: palette.keywordFont, to: match.range)
            }
            enumerate(htmlAttrNameRegex, in: text, range: bodyRange) { match in
                applyToken(palette.attributeColor, to: match.range)
            }
        }
        if language == .css {
            enumerate(cssSelectorRegex, in: text, range: bodyRange) { match in
                applyToken(palette.typeColor, to: match.range)
            }
            enumerate(cssPropertyRegex, in: text, range: bodyRange) { match in
                guard match.numberOfRanges > 1 else { return }
                applyToken(palette.callColor, to: match.range(at: 1))
            }
            enumerate(cssHexColorRegex, in: text, range: bodyRange) { match in
                applyToken(palette.numberColor, to: match.range)
            }
            enumerate(cssUnitNumberRegex, in: text, range: bodyRange) { match in
                applyToken(palette.numberColor, to: match.range)
            }
        }

        // 4. Nombres
        if language != .markup && language != .css {
            enumerate(numberRegex, in: text, range: bodyRange) { match in
                applyToken(palette.numberColor, to: match.range)
            }
        }

        // 5. Noms déclarés après func / struct / class / enum / protocol / extension / actor
        let keywords: Set<String>?
        switch language {
        case .swift:      keywords = swiftKeywords
        case .python:     keywords = pythonKeywords
        case .javascript: keywords = jsKeywords
        case .cLike:      keywords = cLikeKeywords
        case .shell:      keywords = shellKeywords
        case .json, .markup, .css, .generic:
            keywords = nil
        }

        if language == .swift || language == .python || language == .javascript || language == .cLike {
            let nsText = text as NSString
            enumerate(declarationNameRegex, in: text, range: bodyRange) { match in
                guard match.numberOfRanges > 1 else { return }
                let nameRange = match.range(at: 1)
                let word = nsText.substring(with: nameRange)
                if let first = word.first, first.isUppercase {
                    applyToken(palette.typeColor, to: nameRange)
                } else {
                    applyToken(palette.callColor, to: nameRange)
                }
            }
        }

        // 6. Mots-clés et types (CamelCase)
        if let keywords {
            let nsText = text as NSString
            enumerate(identifierRegex, in: text, range: bodyRange) { match in
                let word = nsText.substring(with: match.range)
                if keywords.contains(word) {
                    applyToken(palette.keywordColor, font: palette.keywordFont, to: match.range)
                } else if let first = word.first, first.isUppercase, word.dropFirst().contains(where: \.isLowercase) {
                    applyToken(palette.typeColor, to: match.range)
                }
            }
        }

        // 7. Membres après un point (.padding, .dark, .shared), appels foo(...) et labels d'arguments (size:, weight:)
        if language == .swift || language == .python || language == .javascript || language == .cLike {
            let nsText = text as NSString
            enumerate(dotMemberRegex, in: text, range: bodyRange) { match in
                let word = nsText.substring(with: match.range)
                if let keywords, keywords.contains(word) { return }
                applyToken(palette.propertyColor, to: match.range)
            }
            enumerate(functionCallRegex, in: text, range: bodyRange) { match in
                let word = nsText.substring(with: match.range)
                if let keywords, keywords.contains(word) { return }
                applyToken(palette.callColor, to: match.range)
            }
            if language == .swift {
                enumerate(argumentLabelRegex, in: text, range: bodyRange) { match in
                    let word = nsText.substring(with: match.range)
                    if let keywords, keywords.contains(word) { return }
                    applyToken(palette.callColor, to: match.range)
                }
            }
        }
    }

    /// Colore une chaîne Swift tout en laissant le contenu de `\(...)` libre pour les règles suivantes.
    private static func applySwiftStringWithInterpolations(
        in text: String,
        stringRange: NSRange,
        textStorage: NSTextStorage,
        palette: CodeSyntaxPalette,
        applyToken: (NSColor, NSFont?, NSRange) -> Void
    ) {
        let nsText = text as NSString
        let end = NSMaxRange(stringRange)
        var cursor = stringRange.location
        var scan = stringRange.location + 1

        while scan < end - 1 {
            let ch = nsText.character(at: scan)
            if ch == 92 { // '\'
                if scan + 2 < end && nsText.character(at: scan + 1) == 40 { // "\("
                    let prefixRange = NSRange(location: cursor, length: (scan + 2) - cursor)
                    applyToken(palette.stringColor, nil, prefixRange)

                    var depth = 1
                    var innerScan = scan + 2
                    while innerScan < end - 1 && depth > 0 {
                        let innerCh = nsText.character(at: innerScan)
                        if innerCh == 40 { depth += 1 }
                        else if innerCh == 41 { depth -= 1 }
                        innerScan += 1
                    }

                    if depth == 0 {
                        let closeParenRange = NSRange(location: innerScan - 1, length: 1)
                        applyToken(palette.stringColor, nil, closeParenRange)
                        cursor = innerScan
                        scan = innerScan
                        continue
                    }
                }
                scan += 2
                continue
            }
            scan += 1
        }

        if cursor < end {
            applyToken(palette.stringColor, nil, NSRange(location: cursor, length: end - cursor))
        }
    }

    private static func enumerate(
        _ regex: NSRegularExpression,
        in text: String,
        range: NSRange,
        body: (NSTextCheckingResult) -> Void
    ) {
        regex.enumerateMatches(in: text, options: [], range: range) { match, _, _ in
            if let match {
                body(match)
            }
        }
    }
}
