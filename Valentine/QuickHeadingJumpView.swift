import SwiftUI

struct QuickHeadingItem: Identifiable, Hashable {
    let id: Int
    let level: Int
    let title: String
    let lineRange: NSRange
}

struct QuickHeadingJumpView: View {
    let headings: [QuickHeadingItem]
    let onSelect: (QuickHeadingItem) -> Void
    let onDismiss: () -> Void

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @FocusState private var isSearchFocused: Bool

    private var filteredHeadings: [QuickHeadingItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return headings }
        return headings.filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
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

                                        Text(item.title)
                                            .font(.system(size: 13, weight: item.level <= 2 ? .semibold : .regular))
                                            .lineLimit(1)
                                            .foregroundStyle(.primary)

                                        Spacer()
                                    }
                                    .padding(.leading, CGFloat(10 + (item.level - 1) * 12))
                                    .padding(.trailing, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(index == selectedIndex
                                                  ? Color(nsColor: ValentinePalette.olivettiRedNS).opacity(0.16)
                                                  : Color.clear)
                                    )
                                }
                                .buttonStyle(.plain)
                                .id(item.id)
                            }
                        }
                        .padding(6)
                    }
                    .frame(maxHeight: 280)
                    .onChange(of: selectedIndex) { _, newIndex in
                        guard filteredHeadings.indices.contains(newIndex) else { return }
                        withAnimation(.easeOut(duration: 0.12)) {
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
                .stroke(Color.primary.opacity(0.12), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
        .onAppear {
            isSearchFocused = true
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
        .onKeyPress(.upArrow) {
            if selectedIndex > 0 { selectedIndex -= 1 }
            return .handled
        }
        .onKeyPress(.downArrow) {
            if selectedIndex < filteredHeadings.count - 1 { selectedIndex += 1 }
            return .handled
        }
        .onKeyPress(.escape) {
            onDismiss()
            return .handled
        }
    }

    private func confirmSelection() {
        guard filteredHeadings.indices.contains(selectedIndex) else { return }
        onSelect(filteredHeadings[selectedIndex])
    }
}
