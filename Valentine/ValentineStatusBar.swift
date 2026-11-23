import SwiftUI

struct ValentineStatusBar: View {
    let text: String
    let isModified: Bool

    @ObservedObject private var typography = ValentineTypographySettings.shared
    @State private var isShowingTypographyPopover = false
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

    private var effectiveColorScheme: ColorScheme {
        typography.backgroundPreset.isDark ? .dark : .light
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

                Button {
                    isShowingTypographyPopover.toggle()
                } label: {
                    Image(systemName: isShowingTypographyPopover ? "gearshape.fill" : "gearshape")
                        .renderingMode(.template)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(olivettiRed)
                        .frame(width: 22, height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(isShowingTypographyPopover ? olivettiRed.opacity(0.12) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .tint(olivettiRed)
                .help("Réglages typographiques")
                .popover(isPresented: $isShowingTypographyPopover, arrowEdge: .top) {
                    ValentineTypographyPopoverView(typography: typography)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 26)
            .background(Color(nsColor: typography.backgroundPreset.backgroundColor))
            .environment(\.colorScheme, effectiveColorScheme)
        }
        .colorScheme(effectiveColorScheme)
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

private struct ValentineTypographyPopoverView: View {
    @ObservedObject var typography: ValentineTypographySettings

    private let olivettiRed = Color(red: 0.85, green: 0.18, blue: 0.16)
    private let inactiveLabelColor = Color.secondary.opacity(0.6)
    private let sizePresets = ValentineFontSizePreset.allCases
    private let spacingPresets = ValentineLineSpacingPreset.allCases
    private let indentPresets = ValentineFirstLineIndentPreset.allCases
    private let backgroundPresets = ValentineBackgroundPreset.allCases

    private var isDefaultTypography: Bool {
        typography.sizePreset == .m
            && typography.lineSpacingPreset == .oneHalf
            && typography.firstLineIndentPreset == .none
            && typography.backgroundPreset == .white
    }

    private var sizeIndex: Int {
        sizePresets.firstIndex(of: typography.sizePreset) ?? 2
    }

    private var spacingIndex: Int {
        spacingPresets.firstIndex(of: typography.lineSpacingPreset) ?? 2
    }

    private var indentIndex: Int {
        indentPresets.firstIndex(of: typography.firstLineIndentPreset) ?? 0
    }

    private var sizeIndexBinding: Binding<Double> {
        Binding(
            get: { Double(sizeIndex) },
            set: { newValue in
                let index = min(max(Int(newValue.rounded()), 0), sizePresets.count - 1)
                typography.sizePreset = sizePresets[index]
            }
        )
    }

    private var spacingIndexBinding: Binding<Double> {
        Binding(
            get: { Double(spacingIndex) },
            set: { newValue in
                let index = min(max(Int(newValue.rounded()), 0), spacingPresets.count - 1)
                typography.lineSpacingPreset = spacingPresets[index]
            }
        )
    }

    private var indentIndexBinding: Binding<Double> {
        Binding(
            get: { Double(indentIndex) },
            set: { newValue in
                let index = min(max(Int(newValue.rounded()), 0), indentPresets.count - 1)
                typography.firstLineIndentPreset = indentPresets[index]
            }
        )
    }

    var body: some View {
        let indentCount = typography.firstLineIndentCharacters

        VStack(alignment: .leading, spacing: 15) {
            settingBlock(
                title: "Papier",
                value: typography.backgroundPreset.title
            ) {
                HStack(spacing: 0) {
                    ForEach(Array(backgroundPresets.enumerated()), id: \.element.id) { index, preset in
                        let isSelected = typography.backgroundPreset == preset

                        Button {
                            typography.backgroundPreset = preset
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(preset.swatchColor)
                                    .frame(width: 24, height: 24)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                                    )

                                if isSelected {
                                    Circle()
                                        .strokeBorder(olivettiRed, lineWidth: 2)
                                        .frame(width: 30, height: 30)
                                }
                            }
                            .frame(width: 32, height: 32)
                            .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(preset.title)

                        if index < backgroundPresets.count - 1 {
                            Spacer()
                        }
                    }
                }
                .padding(.top, 2)
            }

            Divider()
                .opacity(0.45)

            settingBlock(
                title: "Taille de police",
                value: "\(typography.sizePreset.rawValue) · \(Int(typography.fontSize)) pt"
            ) {
                tickSlider(
                    value: sizeIndexBinding,
                    labels: sizePresets.map(\.rawValue),
                    selectedIndex: sizeIndex,
                    onSelect: { typography.sizePreset = sizePresets[$0] }
                )
            }

            settingBlock(
                title: "Interligne",
                value: typography.lineSpacingPreset.rawValue
            ) {
                tickSlider(
                    value: spacingIndexBinding,
                    labels: spacingPresets.map(\.rawValue),
                    selectedIndex: spacingIndex,
                    onSelect: { typography.lineSpacingPreset = spacingPresets[$0] }
                )
            }

            settingBlock(
                title: "Alinéa",
                value: indentCount == 0 ? "Aucun" : "\(indentCount) car."
            ) {
                tickSlider(
                    value: indentIndexBinding,
                    labels: indentPresets.map(\.label),
                    selectedIndex: indentIndex,
                    onSelect: { typography.firstLineIndentPreset = indentPresets[$0] }
                )
            }

            Divider()
                .opacity(0.45)

            HStack {
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        typography.resetToDefaults()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10, weight: .medium))
                        Text("Réinitialiser")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(isDefaultTypography ? Color.secondary.opacity(0.45) : olivettiRed)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isDefaultTypography)
                .help("Rétablir la typographie et le papier par défaut")
            }
            .padding(.top, -6)
        }
        .padding(16)
        .frame(width: 260)
    }

    @ViewBuilder
    private func tickSlider(
        value: Binding<Double>,
        labels: [String],
        selectedIndex: Int,
        onSelect: @escaping (Int) -> Void
    ) -> some View {
        let maxIndex = max(1, labels.count - 1)
        let thumbInset: CGFloat = 8.5

        VStack(spacing: 4) {
            Slider(
                value: value,
                in: 0...Double(maxIndex),
                step: 1
            )
            .tint(olivettiRed)

            GeometryReader { geometry in
                let usableWidth = max(0, geometry.size.width - (thumbInset * 2))
                ZStack(alignment: .top) {
                    ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                        let ratio = CGFloat(index) / CGFloat(maxIndex)
                        let centerX = thumbInset + usableWidth * ratio

                        Text(label)
                            .font(.system(size: 9.5, weight: selectedIndex == index ? .semibold : .regular))
                            .monospacedDigit()
                            .foregroundStyle(selectedIndex == index ? olivettiRed : inactiveLabelColor)
                            .fixedSize()
                            .position(x: centerX, y: 7)
                            .onTapGesture {
                                onSelect(index)
                            }
                    }
                }
            }
            .frame(height: 14)
        }
    }

    @ViewBuilder
    private func settingBlock<Content: View>(
        title: String,
        value: String,
        @ViewBuilder control: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(value)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
            }

            control()
        }
    }
}
