import SwiftUI

struct ValentineStatisticsTabView: View {
    let statistics: ValentineDocumentStatistics
    let tags: [ValentineDocumentTag]
    let themeAccentColor: Color
    let inspectedRepeatedWord: String?
    let inspectedTagID: String?
    let onSelectRepeatedWord: (String) -> Void
    let onSelectTag: (ValentineDocumentTag) -> Void

    @ObservedObject private var typography = ValentineTypographySettings.shared

    private static let integerFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter
    }()

    private var selectedTagForegroundColor: Color {
        switch typography.backgroundPreset {
        case .system:
            return Color(nsColor: .windowBackgroundColor)
        case .macintosh1984:
            return .white
        case .dosBlue:
            return Color(red: 0.0, green: 0.0, blue: 0.667)
        case .wordStar:
            return .black
        case .greenPhosphor:
            return Color(red: 0.020, green: 0.047, blue: 0.024)
        case .amberTerminal:
            return Color(red: 0.059, green: 0.035, blue: 0.008)
        case .valentine:
            return .white
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("STATISTIQUES")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)

                VStack(spacing: 0) {
                    statisticRow(
                        label: "Caractères",
                        value: formattedNumber(statistics.characters),
                        systemImage: "character"
                    )

                    Divider()
                        .opacity(0.35)
                        .padding(.leading, 26)

                    statisticRow(
                        label: "Mots",
                        value: formattedNumber(statistics.words),
                        systemImage: "textformat.abc"
                    )

                    Divider()
                        .opacity(0.35)
                        .padding(.leading, 26)

                    statisticRow(
                        label: "Phrases",
                        value: formattedNumber(statistics.sentences),
                        systemImage: "text.quote"
                    )

                    Divider()
                        .opacity(0.35)
                        .padding(.leading, 26)

                    statisticRow(
                        label: "Mots par phrase",
                        value: statistics.wordsPerSentenceLabel,
                        systemImage: "divide"
                    )

                    Divider()
                        .opacity(0.35)
                        .padding(.leading, 26)

                    statisticRow(
                        label: "Lignes",
                        value: formattedNumber(statistics.lines),
                        systemImage: "line.3.horizontal"
                    )

                    Divider()
                        .opacity(0.35)
                        .padding(.leading, 26)

                    statisticRow(
                        label: "Paragraphes",
                        value: formattedNumber(statistics.paragraphs),
                        systemImage: "paragraphsign"
                    )

                    Divider()
                        .opacity(0.35)
                        .padding(.leading, 26)

                    statisticRow(
                        label: "Temps de lecture",
                        value: statistics.readingTimeLabel,
                        systemImage: "clock",
                        highlightValue: true
                    )
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )

                if !tags.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("ÉTIQUETTES")
                                .font(.system(size: 10.5, weight: .semibold))
                                .tracking(0.6)
                                .foregroundStyle(.secondary)

                            Spacer()

                            Text("\(tags.count)")
                                .font(.system(size: 10.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.tertiary)
                        }

                        ValentineTagFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                                                    ForEach(tags) { tag in
                                                        let isSelected = inspectedTagID == tag.id

                                                        Button {
                                                            onSelectTag(tag)
                                                        } label: {
                                                            HStack(spacing: 4) {
                                                                Text(tag.displayName)
                                                                    .font(.system(size: 11.5, weight: .medium))
                                                                    .lineLimit(1)

                                                                if tag.count > 1 {
                                                                    Text("\(tag.count)")
                                                                        .font(.system(size: 10, weight: .semibold))
                                                                        .monospacedDigit()
                                                                        .opacity(0.75)
                                                                }
                                                            }
                                                            .foregroundStyle(themeAccentColor)
                                                            .padding(.horizontal, 8)
                                                            .padding(.vertical, 3.5)
                                                            .background(
                                                                Capsule()
                                                                    .fill(themeAccentColor.opacity(isSelected ? 0.16 : 0.10))
                                                            )
                                                            .overlay(
                                                                Capsule()
                                                                    .strokeBorder(themeAccentColor.opacity(isSelected ? 0.55 : 0.34), lineWidth: 1)
                                                            )
                                                        }
                                                        .buttonStyle(.plain)
                                                        .help("Cliquer pour parcourir les occurrences de \(tag.displayName)")
                                                    }
                                                }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.primary.opacity(0.045))
                        )
                    }
                    .padding(.top, 4)
                }

                if !statistics.topRepeatedWords.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("TOP DES RÉPÉTITIONS")
                                .font(.system(size: 10.5, weight: .semibold))
                                .tracking(0.6)
                                .foregroundStyle(.secondary)

                            Spacer()

                            Text("Top \(statistics.topRepeatedWords.count)")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.tertiary)
                        }

                        VStack(spacing: 0) {
                            let maxCount = max(1, statistics.topRepeatedWords.first?.count ?? 1)

                            ForEach(Array(statistics.topRepeatedWords.enumerated()), id: \.element.id) { index, item in
                                let isSelectedWord = inspectedRepeatedWord == item.id

                                Button {
                                    onSelectRepeatedWord(item.id)
                                } label: {
                                    HStack(spacing: 8) {
                                        Text("\(index + 1).")
                                            .font(.system(size: 10.5, weight: .medium))
                                            .monospacedDigit()
                                            .foregroundStyle(.tertiary)
                                            .frame(width: 18, alignment: .trailing)

                                        Text(item.displayWord)
                                            .font(.system(size: 12, weight: isSelectedWord ? .semibold : .regular))
                                            .foregroundStyle(isSelectedWord ? themeAccentColor : .primary)
                                            .lineLimit(1)

                                        Spacer(minLength: 6)

                                        Capsule()
                                            .fill(themeAccentColor.opacity(isSelectedWord ? 0.35 : 0.16))
                                            .frame(
                                                width: max(8, 36 * (CGFloat(item.count) / CGFloat(maxCount))),
                                                height: 4
                                            )

                                        Text("\(formattedNumber(item.count))×")
                                            .font(.system(size: 11.5, weight: .medium))
                                            .monospacedDigit()
                                            .foregroundStyle(isSelectedWord ? themeAccentColor : .secondary)
                                            .frame(minWidth: 28, alignment: .trailing)
                                    }
                                    .padding(.vertical, 7)
                                    .padding(.horizontal, 4)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help("Cliquer pour localiser les occurrences de « \(item.displayWord) »")

                                if index < statistics.topRepeatedWords.count - 1 {
                                    Divider()
                                        .opacity(0.35)
                                        .padding(.leading, 26)
                                }
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.primary.opacity(0.045))
                        )
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func statisticRow(
        label: String,
        value: String,
        systemImage: String,
        highlightValue: Bool = false
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 16, alignment: .center)

            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Text(value)
                .font(.system(size: 12, weight: highlightValue ? .semibold : .medium))
                .monospacedDigit()
                .foregroundStyle(highlightValue ? themeAccentColor : .secondary)
        }
        .padding(.vertical, 8)
    }

    private func formattedNumber(_ number: Int) -> String {
        Self.integerFormatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }
}

private struct ValentineTagFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }

        return CGSize(width: proposal.width ?? currentX, height: currentY + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
