import SwiftUI

struct QuickHeadingItem: Identifiable, Hashable {
    let id: Int
    let level: Int
    let title: String
    let lineRange: NSRange
}

struct QuickHeadingJumpView: View {
    let headings: [QuickHeadingItem]
    var currentCaretLocation: Int? = nil
    let onSelect: (QuickHeadingItem) -> Void
    let onDismiss: () -> Void

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @State private var shouldScrollToSelection: Bool = false
    @FocusState private var isSearchFocused: Bool

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredHeadings: [QuickHeadingItem] {
        guard !trimmedQuery.isEmpty else { return headings }
        return headings.filter {
            $0.title.range(
                of: trimmedQuery,
                options: [.caseInsensitive, .diacriticInsensitive]
            ) != nil
        }
    }

    private var initialSelectedIndex: Int {
        guard let caret = currentCaretLocation, !headings.isEmpty else { return 0 }
        return headings.lastIndex(where: { $0.lineRange.location <= caret }) ?? 0
    }

    var body: some View {
        VStack(spacing: 0) {
            // Champ de recherche
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color(nsColor: ValentinePalette.olivettiRedNS))
                    .font(.system(size: 13, weight: .semibold))

                TextField("Aller au titre…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .focused($isSearchFocused)
                    .onSubmit {
                        confirmSelection()
                    }

                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider()

            // Liste des titres filtrés
            if filteredHeadings.isEmpty {
                Text("Aucun titre trouvé")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(filteredHeadings.enumerated()), id: \.element.id) { index, item in
                                Button {
                                    onSelect(item)
                                } label: {
                                    HStack(spacing: 8) {
                                        Text("H\(item.level)")
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(Color(nsColor: ValentinePalette.headingNS(for: item.level)))
                                            .frame(width: 22, alignment: .leading)

                                        Text(highlightedTitle(item.title, query: trimmedQuery, isBold: item.level <= 2))
                                            .font(.system(size: 13, weight: item.level <= 2 ? .semibold : .regular))
                                            .lineLimit(1)

                                        Spacer()
                                    }
                                    .padding(.leading, CGFloat(10 + (item.level - 1) * 12))
                                    .padding(.trailing, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(index == selectedIndex
                                                  ? Color(nsColor: ValentinePalette.olivettiRedNS).opacity(0.38)
                                                  : Color.clear)
                                    )
                                }
                                .buttonStyle(.plain)
                                .id(item.id)
                                .onHover { hovering in
                                    if hovering {
                                        shouldScrollToSelection = false
                                        selectedIndex = index
                                    }
                                }
                            }
                        }
                        .padding(6)
                    }
                    .frame(maxHeight: 280)
                    .onAppear {
                        let startIdx = initialSelectedIndex
                        selectedIndex = startIdx
                        if filteredHeadings.indices.contains(startIdx) {
                            proxy.scrollTo(filteredHeadings[startIdx].id, anchor: .center)
                        }
                    }
                    .onChange(of: selectedIndex) { _, newIndex in
                        guard shouldScrollToSelection,
                              filteredHeadings.indices.contains(newIndex) else { return }
                        shouldScrollToSelection = false
                        withAnimation(.easeInOut(duration: 0.28)) {
                            proxy.scrollTo(filteredHeadings[newIndex].id, anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(width: 420)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color(nsColor: ValentinePalette.olivettiRedNS).opacity(0.65), lineWidth: 1)
                )        .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
        .onAppear {
            isSearchFocused = true
        }
        .onChange(of: query) { _, _ in
            shouldScrollToSelection = true
            selectedIndex = 0
        }
        .onKeyPress(.upArrow) {
            moveSelection(by: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            moveSelection(by: 1)
            return .handled
        }
        .onKeyPress(.escape) {
            onDismiss()
            return .handled
        }
    }

    private func moveSelection(by delta: Int) {
        let count = filteredHeadings.count
        guard count > 0 else { return }
        shouldScrollToSelection = true
        selectedIndex = (selectedIndex + delta + count) % count
    }

    private func confirmSelection() {
        guard filteredHeadings.indices.contains(selectedIndex) else { return }
        onSelect(filteredHeadings[selectedIndex])
    }

    private func highlightedTitle(_ title: String, query: String, isBold: Bool) -> AttributedString {
        var attributed = AttributedString(title)
        attributed.foregroundColor = .primary

        guard !query.isEmpty,
              let range = title.range(
                of: query,
                options: [.caseInsensitive, .diacriticInsensitive]
              ),
              let attrRange = Range(range, in: attributed) else {
            return attributed
        }

        attributed[attrRange].foregroundColor = Color(nsColor: ValentinePalette.olivettiRedNS)
        if !isBold {
            attributed[attrRange].inlinePresentationIntent = .stronglyEmphasized
        }
        return attributed
    }
}
