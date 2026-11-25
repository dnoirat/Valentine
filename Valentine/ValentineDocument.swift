import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static var markdown: UTType {
        UTType(importedAs: "net.daringfireball.markdown")
    }
}

struct ValentineDocument: FileDocument {
    static let defaultText = """
    # Valentine

    Commencez à écrire…

    > Pensez à enregistrer ce fichier une première fois (⌘S) afin d'activer la sauvegarde automatique.
    """

    var text: String

    init(text: String = ValentineDocument.defaultText) {
        self.text = text
    }

    static var readableContentTypes: [UTType] { [.markdown, .plainText] }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let string = String(data: data, encoding: .utf8)
        else {
            throw CocoaError(.fileReadCorruptFile)
        }
        text = string
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let data = Data(text.utf8)
        return .init(regularFileWithContents: data)
    }
}
