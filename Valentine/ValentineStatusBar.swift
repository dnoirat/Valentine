import SwiftUI

struct ValentineStatusBar: View {
    let text: String
    let isModified: Bool

    @ObservedObject private var typography = ValentineTypographySettings.shared
    @State private var isShowingStatsPopover = false

    private let olivettiRed = Color(red: 0.85, green: 0.18, blue: 0.16)
    private let olivettiOrange = Color(red: 0.93, green: 0.48, blue: 0.12)

    private var stats: (words: Int, characters: Int, lines: Int) {
        let characters = text.count
        let lines = text.isEmpty ? 0 : text.components(separatedBy: .newlines).count

        var words = 0
        text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: [.byWords, .substringNotRequired]) { _, _, _, _ in
            words += 1
        }

        return (words, characters, lines)
    }

    var body: some View {
        let currentStats = stats

        VStack(spacing: 0) {
            Divider()
                .opacity(0.35)

            HStack(spacing: 14) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(isModified ? olivettiOrange : olivettiRed)
                        .frame(width: 8, height: 8)
                        .shadow(
                            color: (isModified ? olivettiOrange : olivettiRed).opacity(0.35),
                            radius: 2.5
                        )
                        .animation(.easeInOut(duration: 0.2), value: isModified)

                    Text(isModified ? "Modification en cours" : "Enregistré")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .help(isModified ? "Modifications en attente d'enregistrement" : "Document enregistré sur le disque")

                Spacer()

                Button {
                    isShowingStatsPopover.toggle()
                } label: {
                    Text("\(currentStats.words) \(currentStats.words > 1 ? "mots" : "mot")")
                        .font(.system(size: 11, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(isShowingStatsPopover ? .primary : .secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(isShowingStatsPopover ? Color.primary.opacity(0.08) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Afficher les statistiques du document")
                .popover(isPresented: $isShowingStatsPopover, arrowEdge: .top) {
                    ValentineStatsPopoverView(
                        words: currentStats.words,
                        characters: currentStats.characters,
                        lines: currentStats.lines
                    )
                }

                Divider()
                    .frame(height: 11)
                    .opacity(0.45)

                ValentineOpenSettingsButton(olivettiRed: olivettiRed)
            }
            .padding(.horizontal, 16)
            .frame(height: 26)
            .background(Color(nsColor: typography.backgroundPreset.backgroundColor))
        }
        .preferredColorScheme(typography.backgroundPreset.colorScheme)
    }
}

private struct ValentineOpenSettingsButton: View {
    let olivettiRed: Color

    var body: some View {
        if #available(macOS 14.0, *) {
            ModernOpenSettingsButton(olivettiRed: olivettiRed)
        } else {
            Button {
                ValentineSettingsNavigation.shared.open(tab: .editor)
            } label: {
                gearIcon
            }
            .buttonStyle(.plain)
            .tint(olivettiRed)
            .help("Ouvrir les réglages de l'éditeur (⌘,)")
        }
    }

    private var gearIcon: some View {
        Image(systemName: "gearshape")
            .renderingMode(.template)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(olivettiRed)
            .frame(width: 22, height: 20)
            .contentShape(Rectangle())
    }
}

@available(macOS 14.0, *)
private struct ModernOpenSettingsButton: View {
    let olivettiRed: Color
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button {
            ValentineSettingsNavigation.shared.selectedTab = .editor
            openSettings()
        } label: {
            Image(systemName: "gearshape")
                .renderingMode(.template)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(olivettiRed)
                .frame(width: 22, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tint(olivettiRed)
        .help("Ouvrir les réglages de l'éditeur (⌘,)")
    }
}

private struct ValentineStatsPopoverView: View {
    let words: Int
    let characters: Int
    let lines: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            statRow(label: "Mots", value: words)
            statRow(label: "Caractères", value: characters)
            statRow(label: "Lignes", value: lines)
        }
        .padding(14)
        .frame(width: 170)
    }

    private func statRow(label: String, value: Int) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Text("\(value)")
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
    }
}
