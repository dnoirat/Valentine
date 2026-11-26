import SwiftUI
import AppKit

struct ValentineImagePreviewView: View {
    let imageURL: URL

    @ObservedObject private var typography = ValentineTypographySettings.shared
    @State private var loadedImage: NSImage?
    @State private var pixelSize: CGSize?
    @State private var fileSizeText: String = ""
    @State private var loadFailed = false

    private let olivettiRed = Color(red: 0.85, green: 0.18, blue: 0.16)

    var body: some View {
        let snapshot = typography.snapshot

        ZStack {
            Color(nsColor: snapshot.backgroundColor)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Spacer(minLength: 44)

                if let image = loadedImage {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
                        )
                        .shadow(color: Color.black.opacity(0.08), radius: 14, x: 0, y: 6)
                        .padding(.horizontal, 40)
                } else if loadFailed {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.system(size: 28))
                            .foregroundStyle(olivettiRed)
                        Text("Impossible d'afficher l'image")
                            .font(Font(snapshot.fontFamily.makeFont(size: 14, weight: .regular)))
                            .foregroundStyle(Color(nsColor: snapshot.secondaryTextColor))
                    }
                } else {
                    ProgressView()
                        .controlSize(.small)
                }

                VStack(spacing: 4) {
                    Text(imageURL.lastPathComponent)
                        .font(Font(snapshot.fontFamily.makeFont(size: 13, weight: .bold)))
                        .foregroundStyle(Color(nsColor: snapshot.textColor))

                    if !metadataSubtitle.isEmpty {
                        Text(metadataSubtitle)
                            .font(Font(snapshot.fontFamily.makeFont(size: 11.5, weight: .regular)))
                            .foregroundStyle(Color(nsColor: snapshot.secondaryTextColor))
                    }
                }

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([imageURL])
                } label: {
                    Label("Révéler dans le Finder", systemImage: "folder")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer(minLength: 28)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ValentineWindowChromeConfigurator(snapshot: snapshot))
        .onAppear(perform: loadMetadataAndImage)
        .onChange(of: imageURL) { _, _ in
            loadMetadataAndImage()
        }
    }

    private var metadataSubtitle: String {
        var parts: [String] = []
        if let pixelSize, pixelSize.width > 0, pixelSize.height > 0 {
            parts.append("\(Int(pixelSize.width)) × \(Int(pixelSize.height)) px")
        }
        parts.append(imageURL.pathExtension.uppercased())
        if !fileSizeText.isEmpty {
            parts.append(fileSizeText)
        }
        return parts.joined(separator: " · ")
    }

    private func loadMetadataAndImage() {
        loadedImage = nil
        pixelSize = nil
        loadFailed = false

        if let values = try? imageURL.resourceValues(forKeys: [.fileSizeKey]),
           let bytes = values.fileSize {
            fileSizeText = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
        } else {
            fileSizeText = ""
        }

        ValentineImageStore.shared.loadImage(at: imageURL) { image in
            guard let image else {
                loadFailed = true
                return
            }
            loadedImage = image
            if let rep = image.representations.first, rep.pixelsWide > 0, rep.pixelsHigh > 0 {
                pixelSize = CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
            } else {
                pixelSize = image.size
            }
        }
    }
}
