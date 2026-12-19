import SwiftUI

struct ValentineStatisticsTabView: View {
    let statistics: ValentineDocumentStatistics
    let themeAccentColor: Color
    let inspectedRepeatedWord: String?
    let onSelectRepeatedWord: (String) -> Void

    private static let integerFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter
    }()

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
