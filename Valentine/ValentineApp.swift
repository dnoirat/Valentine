import SwiftUI 
import AppKit

extension Notification.Name {
    static let valentineFormatBold = Notification.Name("valentineFormatBold")
    static let valentineFormatItalic = Notification.Name("valentineFormatItalic")
    static let valentineFormatStrikethrough = Notification.Name("valentineFormatStrikethrough")
    static let valentineFormatHighlight = Notification.Name("valentineFormatHighlight")
    static let valentineFormatInlineCode = Notification.Name("valentineFormatInlineCode")
    static let valentineFormatCodeBlock = Notification.Name("valentineFormatCodeBlock")
    static let valentineFormatHeading = Notification.Name("valentineFormatHeading")
    static let valentineFormatBlockquote = Notification.Name("valentineFormatBlockquote")
    static let valentineFormatBulletList = Notification.Name("valentineFormatBulletList")
    static let valentineFormatNumberedList = Notification.Name("valentineFormatNumberedList")
    static let valentineFormatLink = Notification.Name("valentineFormatLink")
    static let valentineFormatHorizontalRule = Notification.Name("valentineFormatHorizontalRule")
    static let valentineFormatFootnote = Notification.Name("valentineFormatFootnote")
    static let valentineFormatComment = Notification.Name("valentineFormatComment")
}

@main
struct ValentineApp: App {
    @FocusedValue(\.textView) private var focusedTextView

    var body: some Scene {
        DocumentGroup(newDocument: ValentineDocument()) { configuration in
                    ValentineEditorView(text: configuration.$document.text)
                }
        .commands {
            CommandMenu("Balisage") {
                Button("Gras") {
                    postOrApply(.bold, notification: .valentineFormatBold)
                }
                .keyboardShortcut("b", modifiers: [.command])

                Button("Italique") {
                    postOrApply(.italic, notification: .valentineFormatItalic)
                }
                .keyboardShortcut("i", modifiers: [.command])

                Button("Biffé") {
                    postOrApply(.strikethrough, notification: .valentineFormatStrikethrough)
                }
                .keyboardShortcut("x", modifiers: [.command, .shift])

                Button("Surlignage") {
                    postOrApply(.highlight, notification: .valentineFormatHighlight)
                }
                .keyboardShortcut("h", modifiers: [.command, .shift])

                Divider()

                Button("Code inline") {
                    postOrApply(.inlineCode, notification: .valentineFormatInlineCode)
                }
                .keyboardShortcut("e", modifiers: [.command])

                Button("Bloc de code") {
                    postOrApply(.codeBlock, notification: .valentineFormatCodeBlock)
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])

                Menu("Titre") {
                    ForEach(1...6, id: \.self) { level in
                        Button("Titre \(level)") {
                            if let textView = targetTextView() {
                                MarkdownFormatter.apply(.heading(level: level), to: textView)
                            } else {
                                NotificationCenter.default.post(
                                    name: .valentineFormatHeading,
                                    object: level
                                )
                            }
                        }
                    }
                }

                Divider()

                Button("Citation") {
                    postOrApply(.blockquote, notification: .valentineFormatBlockquote)
                }
                .keyboardShortcut("'", modifiers: [.command])

                Button("Liste à puces") {
                    postOrApply(.bulletList, notification: .valentineFormatBulletList)
                }

                Button("Liste numérotée") {
                    postOrApply(.numberedList, notification: .valentineFormatNumberedList)
                }

                Divider()

                Button("Lien") {
                    postOrApply(.link, notification: .valentineFormatLink)
                }
                .keyboardShortcut("k", modifiers: [.command])

                Button("Règle horizontale") {
                    postOrApply(.horizontalRule, notification: .valentineFormatHorizontalRule)
                }

                Button("Note de bas de page") {
                    postOrApply(.footnote, notification: .valentineFormatFootnote)
                }

                Divider()

                Button("Commentaire") {
                    postOrApply(.comment, notification: .valentineFormatComment)
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            }
        }
    }

    private func targetTextView() -> NSTextView? {
        if let focusedTextView {
            return focusedTextView
        }
        return NSApp.keyWindow?.firstResponder as? NSTextView
    }

    private func postOrApply(_ action: MarkdownFormattingAction, notification: Notification.Name) {
        if let textView = targetTextView() {
            MarkdownFormatter.apply(action, to: textView)
        } else {
            NotificationCenter.default.post(name: notification, object: nil)
        }
    }
}
