import SwiftUI
import AppKit

enum ValentineRightInspectorTab: String, CaseIterable, Identifiable {
    case outline
    case statistics
    case goals

    var id: String { rawValue }

    var title: String {
        switch self {
        case .outline:    return "Table des matières"
        case .statistics: return "Statistiques"
        case .goals:      return "Objectifs"
        }
    }

    var systemImage: String {
        switch self {
        case .outline:    return "list.bullet.indent"
        case .statistics: return "chart.bar"
        case .goals:      return "target"
        }
    }
}

enum ValentineGoalUnit: String, CaseIterable, Identifiable {
    case words
    case characters

    var id: String { rawValue }

    var label: String {
        switch self {
        case .words:      return "Mots"
        case .characters: return "Signes"
        }
    }

    var unitSingular: String {
        switch self {
        case .words:      return "mot"
        case .characters: return "signe"
        }
    }

    var unitPlural: String {
        switch self {
        case .words:      return "mots"
        case .characters: return "signes"
        }
    }

    var stepAmount: Int {
        switch self {
        case .words:      return 100
        case .characters: return 500
        }
    }

    var quickPresets: [Int] {
        switch self {
        case .words:      return [500, 1_000, 2_500, 5_000]
        case .characters: return [1_500, 5_000, 10_000, 20_000]
        }
    }
}

struct ValentineHeadingNode: Identifiable, Equatable {
    let id: String
    let level: Int
    let title: String
    let range: NSRange
    var children: [ValentineHeadingNode]
}

struct ValentineDocumentStatistics: Equatable {
    let characters: Int
    let words: Int
    let sentences: Int
    let wordsPerSentenceLabel: String
    let lines: Int
    let paragraphs: Int
    let readingTimeLabel: String

    static let empty = ValentineDocumentStatistics(
        characters: 0,
        words: 0,
        sentences: 0,
        wordsPerSentenceLabel: "0",
        lines: 0,
        paragraphs: 0,
        readingTimeLabel: "0 min"
    )

    private static let averageFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return formatter
    }()

    static func compute(from text: String) -> ValentineDocumentStatistics {
        guard !text.isEmpty else { return .empty }

        let characters = text.count
        let rawLines = text.components(separatedBy: .newlines)
        let lines = rawLines.count
        let paragraphs = rawLines.reduce(into: 0) { count, line in
            if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                count += 1
            }
        }

        var words = 0
        text.enumerateSubstrings(
            in: text.startIndex..<text.endIndex,
            options: [.byWords, .substringNotRequired]
        ) { _, _, _, _ in
            words += 1
        }

        var sentences = 0
        text.enumerateSubstrings(
            in: text.startIndex..<text.endIndex,
            options: [.bySentences]
        ) { substring, _, _, _ in
            if let substring, !substring.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                sentences += 1
            }
        }
        if words > 0 && sentences == 0 {
            sentences = 1
        }

        let wordsPerSentenceLabel: String
        if sentences > 0 && words > 0 {
            let average = Double(words) / Double(sentences)
            wordsPerSentenceLabel = averageFormatter.string(from: NSNumber(value: average)) ?? "0"
        } else {
            wordsPerSentenceLabel = "0"
        }

        let readingTimeLabel = formatReadingTime(wordCount: words)

        return ValentineDocumentStatistics(
            characters: characters,
            words: words,
            sentences: sentences,
            wordsPerSentenceLabel: wordsPerSentenceLabel,
            lines: lines,
            paragraphs: paragraphs,
            readingTimeLabel: readingTimeLabel
        )
    }

    private static func formatReadingTime(wordCount: Int) -> String {
        guard wordCount > 0 else { return "0 min" }

        let wordsPerMinute = 225.0
        let totalMinutes = Int(ceil(Double(wordCount) / wordsPerMinute))

        if wordCount < 115 {
            return "< 1 min"
        }
        if totalMinutes < 60 {
            return "\(totalMinutes) min"
        }
        let hours = totalMinutes / 60
        let remainingMinutes = totalMinutes % 60
        if remainingMinutes == 0 {
            return "\(hours) h"
        }
        return String(format: "%d h %02d", hours, remainingMinutes)
    }
}

struct ValentineRightSidebarView: View {
    let text: String

    @State private var selectedTab: ValentineRightInspectorTab = .outline
    @State private var headingTree: [ValentineHeadingNode] = []
    @State private var flatHeadings: [ValentineHeadingNode] = []
    @State private var collapsedNodeIDs: Set<String> = []
    @State private var statistics: ValentineDocumentStatistics = .empty
    @State private var caretLocation: Int = 0
    @State private var analysisWorkItem: DispatchWorkItem?

    @AppStorage("valentine.goal.isEnabled") private var isGoalEnabled: Bool = true
    @AppStorage("valentine.goal.unit") private var goalUnitRaw: String = ValentineGoalUnit.words.rawValue
    @AppStorage("valentine.goal.target") private var goalTarget: Int = 1_000

    static let olivettiRed = Color(red: 0.85, green: 0.18, blue: 0.16)
    static let goalCompletedGreen = Color(red: 0.18, green: 0.68, blue: 0.36)

    private var goalUnit: ValentineGoalUnit {
        ValentineGoalUnit(rawValue: goalUnitRaw) ?? .words
    }

    private var goalUnitBinding: Binding<ValentineGoalUnit> {
        Binding(
            get: { goalUnit },
            set: { newUnit in
                guard newUnit != goalUnit else { return }
                goalUnitRaw = newUnit.rawValue
                if newUnit == .characters && goalTarget == 1_000 {
                    goalTarget = 5_000
                } else if newUnit == .words && goalTarget == 5_000 {
                    goalTarget = 1_000
                }
            }
        )
    }

    private var goalTargetBinding: Binding<Int> {
        Binding(
            get: { max(1, goalTarget) },
            set: { newValue in
                goalTarget = min(max(1, newValue), 10_000_000)
            }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            inspectorTabBar

            Divider()
                .opacity(0.35)

            switch selectedTab {
            case .outline:
                outlineTabContent
            case .statistics:
                statisticsTabContent
            case .goals:
                goalsTabContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .inspectorColumnWidth(min: 220, ideal: 260, max: 360)
        .onAppear {
            analyzeDocument(from: text)
        }
        .onDisappear {
            analysisWorkItem?.cancel()
            analysisWorkItem = nil
        }
        .onChange(of: text) { _, newText in
            scheduleDocumentAnalysis(from: newText)
        }
        .onReceive(NotificationCenter.default.publisher(for: .valentineEditorSelectionDidChange)) { notification in
            if let location = notification.object as? Int {
                caretLocation = location
            }
        }
    }

    // MARK: - Barre d'onglets (style Ulysses)

    private var inspectorTabBar: some View {
        HStack(spacing: 4) {
            ForEach(ValentineRightInspectorTab.allCases) { tab in
                let isSelected = selectedTab == tab

                Button {
                    selectedTab = tab
                } label: {
                    Image(systemName: tab.systemImage)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? Self.olivettiRed : .secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? Self.olivettiRed.opacity(0.12) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(tab.title)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    // MARK: - Onglet 1 : Table des matières

    private var outlineTabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("TABLE DES MATIÈRES")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)

                if headingTree.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "text.alignleft")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(.tertiary)

                        Text("Aucun titre")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)

                        Text("Utilisez # à ###### dans votre texte pour structurer le document.")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .padding(.horizontal, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                    )
                } else {
                    let activeHeadingID = resolveActiveHeadingID()

                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(headingTree) { node in
                            ValentineHeadingBranchView(
                                node: node,
                                depth: 0,
                                activeHeadingID: activeHeadingID,
                                collapsedNodeIDs: $collapsedNodeIDs,
                                onSelect: navigateToHeading(_:)
                            )
                        }
                    }
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Onglet 2 : Statistiques

    private var statisticsTabContent: some View {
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
                        label: "Lecture moyenne",
                        value: statistics.readingTimeLabel,
                        systemImage: "clock",
                        highlightValue: true
                    )
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Onglet 3 : Objectifs

    private var goalsTabContent: some View {
        let safeTarget = max(1, goalTarget)
        let currentCount = goalUnit == .words ? statistics.words : statistics.characters
        let rawRatio = Double(currentCount) / Double(safeTarget)
        let clampedProgress = min(max(rawRatio, 0), 1)
        let percentage = Int((rawRatio * 100).rounded(.down))
        let isCompleted = currentCount >= safeTarget
        let accentColor = isCompleted ? Self.goalCompletedGreen : Self.olivettiRed

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("OBJECTIF D'ÉCRITURE")
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Toggle("", isOn: $isGoalEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .tint(Self.olivettiRed)
                        .help(isGoalEnabled ? "Désactiver l'objectif" : "Activer l'objectif")
                }

                // Représentation graphique (Réalisé / Attendu)
                VStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .stroke(Color.primary.opacity(0.09), lineWidth: 10)

                        Circle()
                            .trim(from: 0, to: isGoalEnabled ? clampedProgress : 0)
                            .stroke(
                                accentColor,
                                style: StrokeStyle(lineWidth: 10, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .animation(.easeOut(duration: 0.25), value: clampedProgress)
                            .animation(.easeInOut(duration: 0.2), value: isGoalEnabled)

                        VStack(spacing: 3) {
                            if isGoalEnabled {
                                if isCompleted {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(Self.goalCompletedGreen)
                                }

                                Text("\(percentage) %")
                                    .font(.system(size: isCompleted ? 17 : 20, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(isCompleted ? Self.goalCompletedGreen : .primary)

                                Text("\(formattedNumber(currentCount)) / \(formattedNumber(safeTarget))")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("Inactif")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                    .frame(width: 132, height: 132)
                    .padding(.top, 4)

                    if isGoalEnabled {
                        VStack(spacing: 4) {
                            HStack(spacing: 4) {
                                Text("Réalisé :")
                                    .foregroundStyle(.secondary)
                                Text("\(formattedNumber(currentCount)) \(currentCount > 1 ? goalUnit.unitPlural : goalUnit.unitSingular)")
                                    .fontWeight(.medium)
                                    .monospacedDigit()
                                    .foregroundStyle(.primary)
                            }
                            .font(.system(size: 11.5))

                            Text(goalStatusSummary(current: currentCount, target: safeTarget, unit: goalUnit))
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundStyle(isCompleted ? Self.goalCompletedGreen : .secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .padding(.horizontal, 10)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )

                // Configuration de l'objectif
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 3) {
                        ForEach(ValentineGoalUnit.allCases) { unit in
                            let isSelected = goalUnit == unit

                            Button {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    goalUnitBinding.wrappedValue = unit
                                }
                            } label: {
                                Text(unit.label)
                                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? Self.olivettiRed : .secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .fill(isSelected ? Self.olivettiRed.opacity(0.14) : Color.clear)
                                    )
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )
                    .disabled(!isGoalEnabled)

                    HStack(spacing: 6) {
                        Text("Attendu")
                            .font(.system(size: 12))
                            .foregroundStyle(.primary)

                        Spacer(minLength: 4)

                        Button {
                            let step = goalUnit.stepAmount
                            goalTargetBinding.wrappedValue = max(step, safeTarget - step)
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 22, height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color.primary.opacity(0.07))
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(!isGoalEnabled || safeTarget <= goalUnit.stepAmount)

                        TextField("", value: goalTargetBinding, formatter: Self.integerFormatter)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 72)
                            .disabled(!isGoalEnabled)

                        Button {
                            goalTargetBinding.wrappedValue = safeTarget + goalUnit.stepAmount
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 22, height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color.primary.opacity(0.07))
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(!isGoalEnabled)
                    }

                    // Raccourcis rapides de cible
                    HStack(spacing: 6) {
                        ForEach(goalUnit.quickPresets, id: \.self) { preset in
                            let isCurrentPreset = safeTarget == preset

                            Button {
                                goalTargetBinding.wrappedValue = preset
                            } label: {
                                Text(formattedNumber(preset))
                                    .font(.system(size: 10.5, weight: isCurrentPreset ? .semibold : .regular))
                                    .monospacedDigit()
                                    .foregroundStyle(isCurrentPreset ? Self.olivettiRed : .secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .fill(isCurrentPreset ? Self.olivettiRed.opacity(0.12) : Color.primary.opacity(0.05))
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(!isGoalEnabled)
                        }
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
                .opacity(isGoalEnabled ? 1.0 : 0.55)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func goalStatusSummary(current: Int, target: Int, unit: ValentineGoalUnit) -> String {
        if current >= target {
            let surplus = current - target
            if surplus == 0 {
                return "Objectif exactement atteint"
            }
            let label = surplus > 1 ? unit.unitPlural : unit.unitSingular
            return "Objectif atteint (+\(formattedNumber(surplus)) \(label))"
        } else {
            let remaining = target - current
            let label = remaining > 1 ? unit.unitPlural : unit.unitSingular
            return "\(formattedNumber(remaining)) \(label) \(remaining > 1 ? "restants" : "restant")"
        }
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
                .foregroundStyle(highlightValue ? Self.olivettiRed : .secondary)
        }
        .padding(.vertical, 8)
    }

    private func formattedNumber(_ number: Int) -> String {
        Self.integerFormatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }

    private static let integerFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter
    }()

    // MARK: - Navigation & détection de la section active

    private func navigateToHeading(_ node: ValentineHeadingNode) {
        caretLocation = node.range.location
        NotificationCenter.default.post(
            name: .valentineNavigateToRange,
            object: NSValue(range: node.range)
        )
    }

    private func resolveActiveHeadingID() -> String? {
        guard !flatHeadings.isEmpty else { return nil }
        var current: ValentineHeadingNode?
        for heading in flatHeadings {
            if heading.range.location <= caretLocation {
                current = heading
            } else {
                break
            }
        }
        return current?.id
    }

    // MARK: - Analyse temporisée du document

    private func scheduleDocumentAnalysis(from source: String) {
        analysisWorkItem?.cancel()
        let workItem = DispatchWorkItem {
            analyzeDocument(from: source)
        }
        analysisWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: workItem)
    }

    private func analyzeDocument(from source: String) {
        let parsedHeadings = ValentineMarkdownOutlineParser.parseHeadings(in: source)
        flatHeadings = parsedHeadings
        headingTree = ValentineMarkdownOutlineParser.buildTree(from: parsedHeadings)
        statistics = ValentineDocumentStatistics.compute(from: source)
    }
}

// MARK: - Branche et ligne récursives (sans AnyView)

private struct ValentineHeadingBranchView: View {
    let node: ValentineHeadingNode
    let depth: Int
    let activeHeadingID: String?
    @Binding var collapsedNodeIDs: Set<String>
    let onSelect: (ValentineHeadingNode) -> Void

    private var hasChildren: Bool {
        !node.children.isEmpty
    }

    private var isExpanded: Bool {
        !collapsedNodeIDs.contains(node.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ValentineHeadingRowView(
                node: node,
                depth: depth,
                hasChildren: hasChildren,
                isExpanded: isExpanded,
                isActive: activeHeadingID == node.id,
                onToggleExpand: toggleCollapse,
                onSelect: { onSelect(node) }
            )

            if hasChildren && isExpanded {
                ForEach(node.children) { child in
                    ValentineHeadingBranchView(
                        node: child,
                        depth: depth + 1,
                        activeHeadingID: activeHeadingID,
                        collapsedNodeIDs: $collapsedNodeIDs,
                        onSelect: onSelect
                    )
                }
            }
        }
    }

    private func toggleCollapse() {
        withAnimation(.easeInOut(duration: 0.14)) {
            if collapsedNodeIDs.contains(node.id) {
                collapsedNodeIDs.remove(node.id)
            } else {
                collapsedNodeIDs.insert(node.id)
            }
        }
    }
}

private struct ValentineHeadingRowView: View {
    let node: ValentineHeadingNode
    let depth: Int
    let hasChildren: Bool
    let isExpanded: Bool
    let isActive: Bool
    let onToggleExpand: () -> Void
    let onSelect: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 4) {
            if hasChildren {
                Button(action: onToggleExpand) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 14, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Color.clear
                    .frame(width: 14, height: 18)
            }

            Button(action: onSelect) {
                HStack(spacing: 6) {
                    Text(node.title)
                        .font(.system(size: fontSize(for: node.level), weight: fontWeight(for: node.level, isActive: isActive)))
                        .foregroundStyle(isActive ? ValentineRightSidebarView.olivettiRed : .primary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, CGFloat(depth) * 12 + 4)
        .padding(.trailing, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(backgroundColor)
        )
        .onHover { hovering in
            isHovering = hovering
        }
    }

    private var backgroundColor: Color {
        if isActive {
            return ValentineRightSidebarView.olivettiRed.opacity(0.11)
        }
        if isHovering {
            return Color.primary.opacity(0.06)
        }
        return Color.clear
    }

    private func fontSize(for level: Int) -> CGFloat {
        switch level {
        case 1: return 12.5
        case 2: return 12.0
        default: return 11.5
        }
    }

    private func fontWeight(for level: Int, isActive: Bool) -> Font.Weight {
        if isActive { return .semibold }
        return level == 1 ? .semibold : .regular
    }
}

// MARK: - Parseur Markdown

private enum ValentineMarkdownOutlineParser {
    private static let headingRegex = try! NSRegularExpression(
        pattern: #"^(#{1,6})([ \t]+)(.*)$"#,
        options: [.anchorsMatchLines]
    )

    static func parseHeadings(in text: String) -> [ValentineHeadingNode] {
        let nsText = text as NSString
        guard nsText.length > 0 else { return [] }

        let codeBlocks = CodeBlockRenderer.findCodeBlockRanges(in: text)
        let fullRange = NSRange(location: 0, length: nsText.length)
        let matches = headingRegex.matches(in: text, options: [], range: fullRange)

        var nodes: [ValentineHeadingNode] = []
        var occurrenceCounter: [String: Int] = [:]

        for match in matches {
            let matchRange = match.range
            if codeBlocks.contains(where: { NSIntersectionRange($0, matchRange).length > 0 }) {
                continue
            }

            let level = match.range(at: 1).length
            let rawTitle = nsText.substring(with: match.range(at: 3))
            let cleanedTitle = cleanHeadingTitle(rawTitle)
            let displayTitle = cleanedTitle.isEmpty ? "Titre sans nom" : cleanedTitle

            let signature = "\(level):\(displayTitle)"
            let count = (occurrenceCounter[signature] ?? 0) + 1
            occurrenceCounter[signature] = count

            nodes.append(
                ValentineHeadingNode(
                    id: "h-\(level)-\(count)-\(displayTitle)",
                    level: level,
                    title: displayTitle,
                    range: matchRange,
                    children: []
                )
            )
        }

        return nodes
    }

    static func buildTree(from flatNodes: [ValentineHeadingNode]) -> [ValentineHeadingNode] {
        var index = 0

        func collectChildren(parentLevel: Int) -> [ValentineHeadingNode] {
            var branch: [ValentineHeadingNode] = []

            while index < flatNodes.count {
                let current = flatNodes[index]
                if current.level <= parentLevel {
                    break
                }
                index += 1
                var nodeWithChildren = current
                nodeWithChildren.children = collectChildren(parentLevel: current.level)
                branch.append(nodeWithChildren)
            }

            return branch
        }

        return collectChildren(parentLevel: 0)
    }

    private static func cleanHeadingTitle(_ raw: String) -> String {
        var title = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        while title.hasSuffix("#") {
            let withoutLast = String(title.dropLast())
            if withoutLast.isEmpty || withoutLast.hasSuffix(" ") || withoutLast.hasSuffix("\t") || withoutLast.hasSuffix("#") {
                title = withoutLast.trimmingCharacters(in: .whitespaces)
            } else {
                break
            }
        }

        for marker in ["**", "__", "~~", "==", "`", "*", "_"] {
            title = title.replacingOccurrences(of: marker, with: "")
        }

        return title.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
