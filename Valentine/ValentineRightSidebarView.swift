import SwiftUI
import AppKit
import Combine
import UserNotifications
import UniformTypeIdentifiers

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

    var maxTarget: Int {
        switch self {
        case .words:      return 100_000
        case .characters: return 500_000
        }
    }
}

struct ValentineHeadingNode: Identifiable, Equatable {
    let id: String
    let level: Int
    let title: String
    let range: NSRange
    let titleRange: NSRange
    let sectionRange: NSRange
    var children: [ValentineHeadingNode]
}

struct ValentineRepeatedWord: Identifiable, Equatable {
    let id: String
    let displayWord: String
    let count: Int
}

struct ValentineDocumentStatistics: Equatable {
    let characters: Int
    let words: Int
    let sentences: Int
    let wordsPerSentenceLabel: String
    let lines: Int
    let paragraphs: Int
    let readingTimeLabel: String
    let topRepeatedWords: [ValentineRepeatedWord]

    static let empty = ValentineDocumentStatistics(
        characters: 0,
        words: 0,
        sentences: 0,
        wordsPerSentenceLabel: "0",
        lines: 0,
        paragraphs: 0,
        readingTimeLabel: "0 min",
        topRepeatedWords: []
    )

    private static let averageFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return formatter
    }()

    private static let commentRegex = try! NSRegularExpression(pattern: #"%%[\s\S]*?%%"#)
    private static let imageRegex = try! NSRegularExpression(pattern: #"!\[([^\]]*)\]\([^)\r\n]+\)"#)
    private static let linkRegex = try! NSRegularExpression(pattern: #"(?<!!)\[([^\]]+)\]\([^)\s]+\)"#)
    private static let headingPrefixRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*#{1,6}[ \t]+"#)
    private static let blockquotePrefixRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*>[ \t]?"#)
    private static let listPrefixRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*(?:[-*+]|\d+\.)[ \t]+"#)
    private static let hrLineRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*([-*_])(?:\s*\1){2,}[ \t]*$"#)
    private static let tableSeparatorRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*\|?(?:[ \t]*:?-{3,}:?[ \t]*\|)+[ \t]*$"#)
    private static let inlineMarkersRegex = try! NSRegularExpression(pattern: #"(\*\*\*|___|\*\*|__|~~|==|`)|(?<!~)~(?!~|\s)([^~\n]+?)(?<!~|\s)~(?!~)"#)

    private static let stopWords: Set<String> = [
        // Français
        "les", "des", "une", "dans", "pour", "par", "sur", "avec", "sans", "sous",
        "vers", "chez", "entre", "parmi", "selon", "contre", "malgré", "hors",
        "que", "qui", "quoi", "dont", "où", "quand", "comment", "pourquoi", "combien",
        "est", "sont", "était", "étaient", "être", "avoir", "ont", "avait", "avaient",
        "fait", "faire", "peut", "peuvent", "doit", "doivent", "faut", "va", "vont",
        "mais", "ou", "et", "donc", "or", "ni", "car", "si", "sinon", "puis", "ensuite",
        "alors", "ainsi", "aussi", "encore", "déjà", "toujours", "jamais", "rien",
        "tout", "tous", "toute", "toutes", "autre", "autres", "même", "mêmes",
        "quel", "quelle", "quels", "quelles", "chaque", "quelque", "quelques",
        "plus", "moins", "très", "trop", "peu", "beaucoup", "bien", "mal",
        "pas", "non", "oui", "ici", "là", "ceci", "cela", "ça", "cet", "cette", "ces",
        "mon", "ton", "son", "notre", "votre", "leur", "leurs", "mes", "tes", "ses", "nos", "vos",
        "nous", "vous", "ils", "elles", "elle", "lui", "eux", "moi", "toi", "soi",
        "aux", "du", "au", "en", "ne", "se", "ce", "de", "la", "le", "un",
        // Anglais
        "the", "and", "for", "are", "but", "not", "you", "all", "any", "can", "had",
        "her", "was", "one", "our", "out", "has", "his", "how", "its", "may", "new",
        "now", "old", "see", "two", "way", "who", "did", "get", "let", "put", "say",
        "she", "too", "use", "that", "with", "have", "this", "will", "your", "from",
        "they", "been", "call", "come", "each", "find", "into", "just", "know",
        "like", "long", "look", "make", "many", "more", "most", "much", "must", "only",
        "over", "such", "take", "than", "them", "then", "there", "these", "thing",
        "those", "time", "very", "what", "when", "where", "which", "while", "would", "about"
    ]

    static func compute(from text: String) -> ValentineDocumentStatistics {
        guard !text.isEmpty else { return .empty }

        let cleanedText = stripMarkdownSyntax(from: text)
        let characters = cleanedText.count
        let rawLines = cleanedText.components(separatedBy: .newlines)
        let lines = cleanedText.isEmpty ? 0 : rawLines.count
        let paragraphs = rawLines.reduce(into: 0) { count, line in
            if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                count += 1
            }
        }

        var words = 0
        cleanedText.enumerateSubstrings(
            in: cleanedText.startIndex..<cleanedText.endIndex,
            options: [.byWords, .substringNotRequired]
        ) { _, _, _, _ in
            words += 1
        }

        var sentences = 0
        cleanedText.enumerateSubstrings(
            in: cleanedText.startIndex..<cleanedText.endIndex,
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
        let topRepeatedWords = computeTopRepeatedWords(from: cleanedText)

        return ValentineDocumentStatistics(
            characters: characters,
            words: words,
            sentences: sentences,
            wordsPerSentenceLabel: wordsPerSentenceLabel,
            lines: lines,
            paragraphs: paragraphs,
            readingTimeLabel: readingTimeLabel,
            topRepeatedWords: topRepeatedWords
        )
    }

    private static func computeTopRepeatedWords(from cleanedText: String, limit: Int = 10) -> [ValentineRepeatedWord] {
        guard !cleanedText.isEmpty else { return [] }

        var counts: [String: (display: String, count: Int)] = [:]

        cleanedText.enumerateSubstrings(
            in: cleanedText.startIndex..<cleanedText.endIndex,
            options: [.byWords]
        ) { substring, _, _, _ in
            guard let rawWord = substring else { return }
            let trimmed = rawWord.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            guard trimmed.count >= 3 else { return }
            if trimmed.allSatisfy(\.isNumber) { return }

            let normalized = trimmed.lowercased()
            guard !stopWords.contains(normalized) else { return }

            if let existing = counts[normalized] {
                counts[normalized] = (display: existing.display, count: existing.count + 1)
            } else {
                counts[normalized] = (display: normalized, count: 1)
            }
        }

        return counts
            .filter { $0.value.count >= 2 }
            .sorted { lhs, rhs in
                if lhs.value.count != rhs.value.count {
                    return lhs.value.count > rhs.value.count
                }
                return lhs.key.localizedStandardCompare(rhs.key) == .orderedAscending
            }
            .prefix(limit)
            .map { entry in
                ValentineRepeatedWord(
                    id: entry.key,
                    displayWord: entry.value.display,
                    count: entry.value.count
                )
            }
    }

    private static func stripMarkdownSyntax(from source: String) -> String {
        let mutable = NSMutableString(string: source)

        // 1. Retirer les blocs de code clôturés (``` ... ```)
        let codeBlocks = CodeBlockRenderer.findCodeBlockRanges(in: source)
        for range in codeBlocks.reversed() {
            mutable.replaceCharacters(in: range, with: "")
        }

        func replaceMatches(_ regex: NSRegularExpression, template: String) {
            let fullRange = NSRange(location: 0, length: mutable.length)
            regex.replaceMatches(in: mutable, options: [], range: fullRange, withTemplate: template)
        }

        // 2. Retirer les commentaires Obsidian/Valentine (%% ... %%)
        replaceMatches(commentRegex, template: "")

        // 3. Conserver uniquement la légende des images et le libellé des liens (ignorer les URLs/chemins)
        replaceMatches(imageRegex, template: "$1")
        replaceMatches(linkRegex, template: "$1")

        // 4. Retirer les séparateurs horizontaux et lignes de structure de tableaux
        replaceMatches(hrLineRegex, template: "")
        replaceMatches(tableSeparatorRegex, template: "")

        // 5. Retirer les préfixes de titres, citations et listes
        replaceMatches(headingPrefixRegex, template: "")
        replaceMatches(blockquotePrefixRegex, template: "")
        replaceMatches(listPrefixRegex, template: "")

        // 6. Retirer les marqueurs de formatage inline (y compris ~souligné~)
        replaceMatches(inlineMarkersRegex, template: "$2")

        // 7. Remplacer les barres verticales de tableaux par des espaces pour éviter de coller les mots
        let pipeRange = NSRange(location: 0, length: mutable.length)
        mutable.replaceOccurrences(of: "|", with: " ", options: [], range: pipeRange)

        return (mutable as String).trimmingCharacters(in: .whitespacesAndNewlines)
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

@MainActor
final class ValentinePomodoroTimer: ObservableObject {
    static let shared = ValentinePomodoroTimer()
    #if DEBUG
    static let defaultDuration: TimeInterval = 15 // 15 secondes en debug
    #else
    static let defaultDuration: TimeInterval = 25 * 60 // 25 minutes
    #endif

    @Published private(set) var remainingSeconds: Int = Int(defaultDuration)
    @Published private(set) var isRunning: Bool = false
    @Published var isCompletedAlertVisible: Bool = false

    private var endDate: Date?
    private var timer: Timer?

    private init() {}

    var progress: Double {
        let elapsed = Self.defaultDuration - Double(remainingSeconds)
        return min(max(elapsed / Self.defaultDuration, 0), 1)
    }

    var formattedRemaining: String {
        let minutes = remainingSeconds / 60
        let seconds = remainingSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    func toggleStartPause() {
        if isRunning {
            pause()
        } else {
            start()
        }
    }

    func start() {
        guard !isRunning else { return }
        if remainingSeconds <= 0 {
            remainingSeconds = Int(Self.defaultDuration)
        }
        isCompletedAlertVisible = false
        isRunning = true
        endDate = Date().addingTimeInterval(TimeInterval(remainingSeconds))
        requestNotificationAuthorizationIfNeeded()

        let newTimer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
        newTimer.tolerance = 0.05
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    func pause() {
        guard isRunning else { return }
        tick()
        isRunning = false
        endDate = nil
        timer?.invalidate()
        timer = nil
    }

    func reset() {
        isRunning = false
        isCompletedAlertVisible = false
        endDate = nil
        timer?.invalidate()
        timer = nil
        remainingSeconds = Int(Self.defaultDuration)
    }

    private func tick() {
        guard isRunning, let endDate else { return }
        let remaining = Int(ceil(endDate.timeIntervalSinceNow))
        if remaining <= 0 {
            remainingSeconds = 0
            completeSession()
        } else if remaining != remainingSeconds {
            remainingSeconds = remaining
        }
    }

    private func completeSession() {
        isRunning = false
        endDate = nil
        timer?.invalidate()
        timer = nil
        isCompletedAlertVisible = true

        if NSSound(named: NSSound.Name("Glass"))?.play() != true {
            NSSound.beep()
        }
        deliverSystemNotification()
    }

    private func requestNotificationAuthorizationIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func deliverSystemNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Session Pomodoro terminée"
        content.body = "Les 25 minutes d’écriture sont écoulées. Prenez une pause !"
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "valentine.pomodoro.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}

struct ValentineRightSidebarView: View {
    let text: String

    @ObservedObject private var typography = ValentineTypographySettings.shared
    @ObservedObject private var pomodoro = ValentinePomodoroTimer.shared
    @State private var selectedTab: ValentineRightInspectorTab = .outline
    @State private var headingTree: [ValentineHeadingNode] = []
    @State private var flatHeadings: [ValentineHeadingNode] = []
    @State private var collapsedNodeIDs: Set<String> = []
    @State private var draggedHeadingID: String?
    @State private var statistics: ValentineDocumentStatistics = .empty
    @State private var inspectedRepeatedWord: String?
    @State private var inspectedOccurrenceIndex: Int = 0
    @State private var caretLocation: Int = 0
    @State private var statisticsWorkItem: DispatchWorkItem?
    @State private var targetDraft: String = ""
    @State private var hasCelebratedCurrentGoal: Bool = false
    @State private var goalCelebrationPulse: Bool = false
    @FocusState private var isTargetFieldFocused: Bool

    @Namespace private var inspectorTabNamespace
    @Namespace private var goalUnitNamespace

    @AppStorage("valentine.goal.isEnabled") private var isGoalEnabled: Bool = true
    @AppStorage("valentine.goal.unit") private var goalUnitRaw: String = ValentineGoalUnit.words.rawValue
    @AppStorage("valentine.goal.target") private var goalTarget: Int = 1_000

    static var accentColor: Color {
        let settings = ValentineTypographySettings.shared
        return settings.backgroundPreset == .system
            ? .accentColor
            : Color(nsColor: settings.snapshot.accentColor)
    }

    private var themeAccentColor: Color {
        typography.backgroundPreset == .system
            ? Color(nsColor: .labelColor)
            : Color(nsColor: typography.snapshot.accentColor)
    }

    static let goalCompletedGreen = Color(red: 0.18, green: 0.68, blue: 0.36)

    private var goalUnit: ValentineGoalUnit {
        ValentineGoalUnit(rawValue: goalUnitRaw) ?? .words
    }

    private func updateGoalUnit(to newUnit: ValentineGoalUnit) {
        guard newUnit != goalUnit else { return }
        let current = max(1, goalTarget)
        let scaled: Int
        if newUnit == .characters {
            scaled = current * 5
        } else {
            scaled = max(100, Int((Double(current) / 5.0).rounded()))
        }
        let step = newUnit.stepAmount
        let snapped = max(step, ((scaled + step / 2) / step) * step)
        goalUnitRaw = newUnit.rawValue
        goalTarget = min(snapped, newUnit.maxTarget)
        syncTargetDraft()
    }

    private func setGoalTarget(_ newValue: Int) {
        let clamped = min(max(1, newValue), goalUnit.maxTarget)
        goalTarget = clamped
        syncTargetDraft()
    }

    private func stepDownTarget(from current: Int) -> Int {
        let step = goalUnit.stepAmount
        if current <= step {
            return max(1, current - 10)
        }
        let remainder = current % step
        return remainder == 0 ? max(1, current - step) : current - remainder
    }

    private func stepUpTarget(from current: Int) -> Int {
        let step = goalUnit.stepAmount
        if current < step {
            return step
        }
        let remainder = current % step
        return remainder == 0 ? current + step : current + (step - remainder)
    }

    private func syncTargetDraft() {
        targetDraft = formattedNumber(max(1, goalTarget))
    }

    private func commitTargetDraft() {
        let digitsOnly = targetDraft.filter(\.isNumber)
        if let parsed = Int(digitsOnly), parsed > 0 {
            setGoalTarget(parsed)
        } else {
            syncTargetDraft()
        }
    }

    private func evaluateGoalCompletion(previousCount: Int? = nil, currentCount: Int) {
        let safeTarget = max(1, goalTarget)
        guard isGoalEnabled, safeTarget > 0 else {
            hasCelebratedCurrentGoal = false
            return
        }

        let isNowCompleted = currentCount >= safeTarget
        if !isNowCompleted {
            hasCelebratedCurrentGoal = false
            return
        }

        guard !hasCelebratedCurrentGoal else { return }
        if let previousCount, previousCount >= safeTarget {
            hasCelebratedCurrentGoal = true
            return
        }

        hasCelebratedCurrentGoal = true

        if let popSound = NSSound(named: NSSound.Name("Pop")) {
            popSound.volume = 0.35
            popSound.play()
        }

        goalCelebrationPulse = false
        withAnimation(.easeOut(duration: 0.85)) {
            goalCelebrationPulse = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) {
            goalCelebrationPulse = false
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            inspectorTabBar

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
        .tint(themeAccentColor)
        .inspectorColumnWidth(min: 220, ideal: 260, max: 360)
        .onAppear {
            analyzeDocumentImmediately(from: text)
            syncTargetDraft()
            let initialCount = goalUnit == .words ? statistics.words : statistics.characters
            hasCelebratedCurrentGoal = initialCount >= max(1, goalTarget)
        }
        .onChange(of: statistics) { oldStats, newStats in
            let oldCount = goalUnit == .words ? oldStats.words : oldStats.characters
            let newCount = goalUnit == .words ? newStats.words : newStats.characters
            evaluateGoalCompletion(previousCount: oldCount, currentCount: newCount)
        }
        .onDisappear {
            commitTargetDraft()
            statisticsWorkItem?.cancel()
            statisticsWorkItem = nil
        }
        .onChange(of: selectedTab) { oldTab, _ in
            if oldTab == .goals {
                commitTargetDraft()
            }
        }
        .onChange(of: text) { _, newText in
            updateHeadingsImmediately(from: newText)
            scheduleStatisticsAnalysis(from: newText)
        }
        .onChange(of: goalTarget) { _, _ in
            if !isTargetFieldFocused {
                syncTargetDraft()
            }
            let currentCount = goalUnit == .words ? statistics.words : statistics.characters
            if currentCount < max(1, goalTarget) {
                hasCelebratedCurrentGoal = false
            }
        }
        .onChange(of: goalUnitRaw) { _, _ in
            let currentCount = goalUnit == .words ? statistics.words : statistics.characters
            hasCelebratedCurrentGoal = currentCount >= max(1, goalTarget)
        }
        .onChange(of: isTargetFieldFocused) { _, focused in
            if !focused {
                commitTargetDraft()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .valentineEditorSelectionDidChange)) { notification in
            if let location = notification.object as? Int {
                if let liveText = notification.userInfo?["text"] as? String {
                    updateHeadingsImmediately(from: liveText)
                }
                caretLocation = location
            }
        }
    }

    // MARK: - Barre d'onglets Liquid Glass

    private var inspectorTabBar: some View {
        ZStack {
            GlassEffectContainer(spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(ValentineRightInspectorTab.allCases) { tab in
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background {
                                if selectedTab == tab {
                                    Capsule()
                                        .fill(.clear)
                                        .glassEffect(.regular, in: .capsule)
                                        .glassEffectID("inspectorActiveTab", in: inspectorTabNamespace)
                                        .matchedGeometryEffect(id: "inspectorSlidingPill", in: inspectorTabNamespace)
                                }
                            }
                    }
                }
            }
            .allowsHitTesting(false)

            HStack(spacing: 4) {
                ForEach(ValentineRightInspectorTab.allCases) { tab in
                    let isSelected = selectedTab == tab

                    Button {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                            selectedTab = tab
                        }
                    } label: {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? themeAccentColor : .secondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(tab.title)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 6)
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
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                    )
                } else {
                    let activeHeadingID = resolveActiveHeadingID()

                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(headingTree) { node in
                            ValentineHeadingBranchView(
                                node: node,
                                depth: 0,
                                activeHeadingID: activeHeadingID,
                                collapsedNodeIDs: $collapsedNodeIDs,
                                draggedHeadingID: $draggedHeadingID,
                                onSelect: navigateToHeading(_:),
                                onMove: moveHeadingSection(sourceID:target:position:)
                            )
                        }
                    }
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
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
                                    jumpToNextOccurrence(of: item.id)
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

    // MARK: - Onglet 3 : Objectifs

    private var goalsTabContent: some View {
        let safeTarget = max(1, goalTarget)
        let currentCount = goalUnit == .words ? statistics.words : statistics.characters
        let rawRatio = Double(currentCount) / Double(safeTarget)
        let clampedProgress = min(max(rawRatio, 0), 1)
        let percentage = Int((rawRatio * 100).rounded(.down))
        let isCompleted = currentCount >= safeTarget
        let ringColor = isCompleted ? Self.goalCompletedGreen : themeAccentColor
        let springAnimation = Animation.spring(response: 0.34, dampingFraction: 0.78)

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
                        .tint(themeAccentColor)
                        .help(isGoalEnabled ? "Désactiver l'objectif" : "Activer l'objectif")
                }

                VStack(spacing: 12) {
                    ZStack {
                        if isGoalEnabled && isCompleted {
                            Circle()
                                .stroke(
                                    Self.goalCompletedGreen.opacity(goalCelebrationPulse ? 0.0 : 0.42),
                                    lineWidth: goalCelebrationPulse ? 2 : 8
                                )
                                .scaleEffect(goalCelebrationPulse ? 1.24 : 0.98)
                        }

                        Circle()
                            .stroke(Color.primary.opacity(0.06), lineWidth: 10)

                        Circle()
                            .trim(from: 0, to: isGoalEnabled ? clampedProgress : 0)
                            .stroke(
                                ringColor,
                                style: StrokeStyle(lineWidth: 10, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .opacity(isGoalEnabled && clampedProgress > 0 ? 1 : 0)
                            .animation(springAnimation, value: clampedProgress)
                            .animation(springAnimation, value: isCompleted)
                            .animation(.easeOut(duration: 0.28), value: isGoalEnabled)

                        VStack(spacing: 3) {
                            if isGoalEnabled {
                                if isCompleted {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(Self.goalCompletedGreen)
                                        .transition(.scale.combined(with: .opacity))
                                }

                                Text("\(percentage) %")
                                    .font(.system(size: isCompleted ? 17 : 20, weight: .semibold))
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                    .foregroundStyle(isCompleted ? Self.goalCompletedGreen : .primary)

                                Text("\(formattedNumber(currentCount)) / \(formattedNumber(safeTarget))")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("Inactif")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 14)
                        .animation(springAnimation, value: isCompleted)
                        .animation(.easeOut(duration: 0.22), value: isGoalEnabled)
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
                                    .contentTransition(.numericText())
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
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )

                VStack(alignment: .leading, spacing: 10) {
                    ZStack {
                        GlassEffectContainer(spacing: 4) {
                            HStack(spacing: 4) {
                                ForEach(ValentineGoalUnit.allCases) { unit in
                                    Color.clear
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 24)
                                        .background {
                                            if goalUnit == unit {
                                                Capsule()
                                                    .fill(.clear)
                                                    .glassEffect(.regular, in: .capsule)
                                                    .glassEffectID("goalUnitPill", in: goalUnitNamespace)
                                                    .matchedGeometryEffect(id: "goalUnitSlidingPill", in: goalUnitNamespace)
                                            }
                                        }
                                }
                            }
                        }
                        .allowsHitTesting(false)

                        HStack(spacing: 4) {
                            ForEach(ValentineGoalUnit.allCases) { unit in
                                let isSelected = goalUnit == unit

                                Button {
                                    withAnimation(springAnimation) {
                                        updateGoalUnit(to: unit)
                                    }
                                } label: {
                                    Text(unit.label)
                                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                                        .foregroundStyle(isSelected ? themeAccentColor : .secondary)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 24)
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(3)
                    .background(
                        Capsule()
                            .fill(Color.primary.opacity(0.05))
                    )
                    .animation(springAnimation, value: goalUnit)
                    .disabled(!isGoalEnabled)

                    HStack(spacing: 6) {
                        Text("Attendu")
                            .font(.system(size: 12))
                            .foregroundStyle(.primary)

                        Spacer(minLength: 4)

                        Button {
                            withAnimation(springAnimation) {
                                setGoalTarget(stepDownTarget(from: safeTarget))
                            }
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 22, height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.primary.opacity(0.07))
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(!isGoalEnabled || safeTarget <= 1)

                        TextField("", text: $targetDraft)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 76)
                            .focused($isTargetFieldFocused)
                            .disabled(!isGoalEnabled)
                            .onSubmit {
                                withAnimation(springAnimation) {
                                    commitTargetDraft()
                                }
                            }

                        Button {
                            withAnimation(springAnimation) {
                                setGoalTarget(stepUpTarget(from: safeTarget))
                            }
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 22, height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.primary.opacity(0.07))
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(!isGoalEnabled || safeTarget >= goalUnit.maxTarget)
                    }

                    HStack(spacing: 6) {
                        ForEach(goalUnit.quickPresets, id: \.self) { preset in
                            let isCurrentPreset = safeTarget == preset

                            Button {
                                withAnimation(springAnimation) {
                                    setGoalTarget(preset)
                                }
                            } label: {
                                Text(formattedNumber(preset))
                                    .font(.system(size: 10.5, weight: isCurrentPreset ? .semibold : .regular))
                                    .monospacedDigit()
                                    .foregroundStyle(isCurrentPreset ? themeAccentColor : .secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .background(
                                        Capsule()
                                            .fill(isCurrentPreset ? themeAccentColor.opacity(0.14) : Color.primary.opacity(0.05))
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(!isGoalEnabled)
                        }
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
                .opacity(isGoalEnabled ? 1.0 : 0.55)

                pomodoroSection(springAnimation: springAnimation)
                    .padding(.top, 12)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func pomodoroSection(springAnimation: Animation) -> some View {
        let isCompleted = pomodoro.isCompletedAlertVisible

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("POMODORO")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)

                Spacer()

                Text("25 min")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                ValentineTomatoGauge(
                    progress: pomodoro.progress,
                    isRunning: pomodoro.isRunning,
                    isCompleted: isCompleted
                )
                .animation(springAnimation, value: pomodoro.progress)
                .animation(springAnimation, value: isCompleted)
                .padding(.top, 2)

                VStack(spacing: 2) {
                    Text(pomodoro.formattedRemaining)
                        .font(.system(size: 22, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(themeAccentColor)

                    Text(pomodoroStatusSubtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Button {
                        withAnimation(springAnimation) {
                            pomodoro.toggleStartPause()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: pomodoro.isRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 10.5, weight: .bold))
                            Text(pomodoro.isRunning ? "Pause" : (pomodoro.remainingSeconds > 0 && pomodoro.remainingSeconds < Int(ValentinePomodoroTimer.defaultDuration) ? "Reprendre" : "Démarrer"))
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(pomodoroButtonIconColor)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(
                            Capsule()
                                .fill(themeAccentColor)
                        )
                    }
                    .buttonStyle(.plain)
                    .help(pomodoro.isRunning ? "Mettre en pause" : "Démarrer le chrono de 25 min")

                    Button {
                        withAnimation(springAnimation) {
                            pomodoro.reset()
                        }
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .background(
                                Circle()
                                    .fill(Color.primary.opacity(0.07))
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(!pomodoro.isRunning && pomodoro.remainingSeconds == Int(ValentinePomodoroTimer.defaultDuration) && !isCompleted)
                    .help("Réinitialiser le minuteur")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
        }
    }

    private var pomodoroButtonIconColor: Color {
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

    private var pomodoroStatusSubtitle: String {
        if pomodoro.isCompletedAlertVisible {
            return "Temps écoulé"
        }
        if pomodoro.isRunning {
            return "En cours…"
        }
        if pomodoro.remainingSeconds < Int(ValentinePomodoroTimer.defaultDuration) {
            return "En pause"
        }
        return "Prêt"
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
                .foregroundStyle(highlightValue ? themeAccentColor : .secondary)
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

    // MARK: - Navigation, répétitions & réorganisation de la table des matières

    private func navigateToHeading(_ node: ValentineHeadingNode) {
        let maxLen = (text as NSString).length
        let safeTargetLoc = min(max(0, node.titleRange.location), maxLen)
        let targetRange = NSRange(location: safeTargetLoc, length: 0)

        caretLocation = safeTargetLoc
        NotificationCenter.default.post(
            name: .valentineNavigateToRange,
            object: NSValue(range: targetRange)
        )
    }

    private func jumpToNextOccurrence(of normalizedWord: String) {
        guard !text.isEmpty else { return }

        var matches: [NSRange] = []
        text.enumerateSubstrings(
            in: text.startIndex..<text.endIndex,
            options: [.byWords]
        ) { substring, substringRange, _, _ in
            guard let rawWord = substring else { return }
            let trimmed = rawWord.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            if trimmed.lowercased() == normalizedWord {
                matches.append(NSRange(substringRange, in: text))
            }
        }

        guard !matches.isEmpty else { return }

        if inspectedRepeatedWord == normalizedWord {
            inspectedOccurrenceIndex = (inspectedOccurrenceIndex + 1) % matches.count
        } else {
            inspectedRepeatedWord = normalizedWord
            if let nextAfterCaret = matches.firstIndex(where: { $0.location >= caretLocation }) {
                inspectedOccurrenceIndex = nextAfterCaret
            } else {
                inspectedOccurrenceIndex = 0
            }
        }

        let targetRange = matches[inspectedOccurrenceIndex]
        caretLocation = targetRange.location
        NotificationCenter.default.post(
            name: .valentineNavigateToRange,
            object: NSValue(range: targetRange)
        )
    }

    private func moveHeadingSection(
        sourceID: String,
        target: ValentineHeadingNode,
        position: ValentineMarkdownOutlineParser.SectionDropPosition
    ) {
        guard let source = flatHeadings.first(where: { $0.id == sourceID }),
              let result = ValentineMarkdownOutlineParser.movingSection(
                source: source,
                target: target,
                position: position,
                in: text
              ) else {
            return
        }

        caretLocation = result.newCaretLocation
        NotificationCenter.default.post(
            name: .valentineReplaceDocumentText,
            object: [
                "text": result.updatedText,
                "caretLocation": result.newCaretLocation
            ]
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

    // MARK: - Mise à jour synchrone des titres & calcul différé des statistiques

    private func updateHeadingsImmediately(from source: String) {
        if source.isEmpty {
            flatHeadings = []
            headingTree = []
            collapsedNodeIDs.removeAll()
            return
        }

        let parsedHeadings = ValentineMarkdownOutlineParser.parseHeadings(in: source)
        let validIDs = Set(parsedHeadings.map(\.id))
        collapsedNodeIDs.formIntersection(validIDs)
        flatHeadings = parsedHeadings
        headingTree = ValentineMarkdownOutlineParser.buildTree(from: parsedHeadings)
    }

    private func scheduleStatisticsAnalysis(from source: String) {
        statisticsWorkItem?.cancel()
        statisticsWorkItem = nil

        if source.isEmpty {
            statistics = .empty
            inspectedRepeatedWord = nil
            inspectedOccurrenceIndex = 0
            return
        }

        let workItem = DispatchWorkItem {
            let stats = ValentineDocumentStatistics.compute(from: source)
            DispatchQueue.main.async {
                guard self.text == source else { return }
                self.statistics = stats
                if let inspected = self.inspectedRepeatedWord,
                   !stats.topRepeatedWords.contains(where: { $0.id == inspected }) {
                    self.inspectedRepeatedWord = nil
                    self.inspectedOccurrenceIndex = 0
                }
            }
        }
        statisticsWorkItem = workItem
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.15, execute: workItem)
    }

    private func analyzeDocumentImmediately(from source: String) {
        statisticsWorkItem?.cancel()
        statisticsWorkItem = nil
        updateHeadingsImmediately(from: source)
        statistics = ValentineDocumentStatistics.compute(from: source)
    }
}

// MARK: - Branche et ligne récursives (sans AnyView)

private struct ValentineInsertionLine: View {
    let color: Color
    let leadingPadding: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Rectangle()
                .fill(color)
                .frame(height: 2)
        }
        .padding(.leading, leadingPadding)
        .padding(.trailing, 6)
        .allowsHitTesting(false)
    }
}

private struct ValentineHeadingBranchView: View {
    let node: ValentineHeadingNode
    let depth: Int
    let activeHeadingID: String?
    @Binding var collapsedNodeIDs: Set<String>
    @Binding var draggedHeadingID: String?
    let onSelect: (ValentineHeadingNode) -> Void
    let onMove: (String, ValentineHeadingNode, ValentineMarkdownOutlineParser.SectionDropPosition) -> Void

    private var hasChildren: Bool {
        !node.children.isEmpty
    }

    private var isExpanded: Bool {
        !collapsedNodeIDs.contains(node.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ValentineHeadingRowView(
                node: node,
                depth: depth,
                hasChildren: hasChildren,
                isExpanded: isExpanded,
                isActive: activeHeadingID == node.id,
                draggedHeadingID: $draggedHeadingID,
                onToggleExpand: toggleCollapse,
                onSelect: { onSelect(node) },
                onMove: onMove
            )

            if hasChildren && isExpanded {
                ForEach(node.children) { child in
                    ValentineHeadingBranchView(
                        node: child,
                        depth: depth + 1,
                        activeHeadingID: activeHeadingID,
                        collapsedNodeIDs: $collapsedNodeIDs,
                        draggedHeadingID: $draggedHeadingID,
                        onSelect: onSelect,
                        onMove: onMove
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
    @ObservedObject private var typography = ValentineTypographySettings.shared
    let node: ValentineHeadingNode
    let depth: Int
    let hasChildren: Bool
    let isExpanded: Bool
    let isActive: Bool
    @Binding var draggedHeadingID: String?
    let onToggleExpand: () -> Void
    let onSelect: () -> Void
    let onMove: (String, ValentineHeadingNode, ValentineMarkdownOutlineParser.SectionDropPosition) -> Void

    @State private var isHovering = false
    @State private var dropPosition: ValentineMarkdownOutlineParser.SectionDropPosition?
    @State private var rowHeight: CGFloat = 28

    private var rowAccentColor: Color {
        typography.backgroundPreset == .system
            ? .accentColor
            : Color(nsColor: typography.snapshot.accentColor)
    }

    var body: some View {
        HStack(spacing: 4) {
            if hasChildren {
                Button(action: onToggleExpand) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 16, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Color.clear
                    .frame(width: 16, height: 20)
            }

            HStack(spacing: 6) {
                Text(node.title)
                    .font(.system(size: fontSize(for: node.level), weight: fontWeight(for: node.level, isActive: isActive)))
                    .foregroundStyle(isActive ? rowAccentColor : .primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                onSelect()
            }
        }
        .padding(.leading, CGFloat(depth) * 12 + 4)
        .padding(.trailing, 8)
        .padding(.vertical, 5)
        .background(
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(backgroundColor)
                    .onAppear { rowHeight = geo.size.height }
                    .onChange(of: geo.size.height) { _, newHeight in
                        rowHeight = newHeight
                    }
            }
        )
        .contentShape(Rectangle())
        .overlay(alignment: .top) {
            if dropPosition == .before {
                ValentineInsertionLine(color: rowAccentColor, leadingPadding: CGFloat(depth) * 12 + 4)
                    .offset(y: -2)
            }
        }
        .overlay(alignment: .bottom) {
            if dropPosition == .after {
                ValentineInsertionLine(color: rowAccentColor, leadingPadding: CGFloat(depth) * 12 + 4)
                    .offset(y: 2)
            }
        }
        .opacity(draggedHeadingID == node.id ? 0.4 : 1.0)
        .onHover { hovering in
            isHovering = hovering
        }
        .onDrag {
            draggedHeadingID = node.id
            return NSItemProvider(object: node.id as NSString)
        } preview: {
            HStack(spacing: 6) {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(rowAccentColor)
                Text(node.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.regularMaterial, in: Capsule())
        }
        .onDrop(
            of: [.utf8PlainText],
            delegate: ValentineHeadingDropDelegate(
                targetNode: node,
                rowHeight: rowHeight,
                draggedHeadingID: $draggedHeadingID,
                dropPosition: $dropPosition,
                onMove: onMove
            )
        )
    }

    private var backgroundColor: Color {
        if isActive {
            return rowAccentColor.opacity(0.11)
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

private struct ValentineHeadingDropDelegate: DropDelegate {
    let targetNode: ValentineHeadingNode
    let rowHeight: CGFloat
    @Binding var draggedHeadingID: String?
    @Binding var dropPosition: ValentineMarkdownOutlineParser.SectionDropPosition?
    let onMove: (String, ValentineHeadingNode, ValentineMarkdownOutlineParser.SectionDropPosition) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        guard let sourceID = draggedHeadingID else {
            return info.hasItemsConforming(to: [.utf8PlainText])
        }
        return sourceID != targetNode.id
    }

    func dropEntered(info: DropInfo) {
        updatePosition(for: info)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        updatePosition(for: info)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        dropPosition = nil
    }

    func performDrop(info: DropInfo) -> Bool {
        let finalPosition = dropPosition ?? (info.location.y < (rowHeight * 0.5) ? .before : .after)
        defer {
            dropPosition = nil
            draggedHeadingID = nil
        }

        if let sourceID = draggedHeadingID {
            onMove(sourceID, targetNode, finalPosition)
            return true
        }

        guard let provider = info.itemProviders(for: [.utf8PlainText]).first else {
            return false
        }

        provider.loadItem(forTypeIdentifier: UTType.utf8PlainText.identifier, options: nil) { data, _ in
            let resolvedID: String?
            if let rawData = data as? Data {
                resolvedID = String(data: rawData, encoding: .utf8)
            } else if let str = data as? String {
                resolvedID = str
            } else {
                resolvedID = nil
            }

            if let resolvedID {
                DispatchQueue.main.async {
                    onMove(resolvedID, targetNode, finalPosition)
                }
            }
        }
        return true
    }

    private func updatePosition(for info: DropInfo) {
        guard draggedHeadingID != targetNode.id else {
            dropPosition = nil
            return
        }
        let threshold = max(10, rowHeight * 0.5)
        let nextPosition: ValentineMarkdownOutlineParser.SectionDropPosition = info.location.y < threshold ? .before : .after
        if dropPosition != nextPosition {
            dropPosition = nextPosition
        }
    }
}

// MARK: - Jauge tomate Pomodoro

private struct ValentineTomatoGauge: View {
    let progress: Double
    let isRunning: Bool
    let isCompleted: Bool

    private static let tomatoRed = Color(red: 0.88, green: 0.22, blue: 0.18)
    private static let stemGreen = Color(red: 0.22, green: 0.56, blue: 0.24)

    private var clampedProgress: Double {
        min(max(progress, 0), 1)
    }

    private var isActiveSession: Bool {
        isRunning || clampedProgress > 0
    }

    /// Au repos (0 % et en pause initiale), la tomate s'affiche pleine ; en session, elle se remplit de 0 à 100 %
    private var fillRatio: CGFloat {
        if isCompleted || !isActiveSession {
            return 1.0
        }
        return CGFloat(clampedProgress)
    }

    private var activeFillColor: Color {
        if isCompleted || !isActiveSession {
            return Self.tomatoRed
        }
        // Mûrit du vert tendre au rouge tomate sur tous les thèmes
        return Color(
            red: 0.34 + (0.88 - 0.34) * clampedProgress,
            green: 0.66 + (0.22 - 0.66) * clampedProgress,
            blue: 0.30 + (0.18 - 0.30) * clampedProgress
        )
    }

    var body: some View {
        let bodyWidth: CGFloat = 68
        let bodyHeight: CGFloat = 56

        ZStack(alignment: .top) {
            // Corps de la tomate (décalé vers le bas pour laisser place au calice)
            ZStack {
                // 1. Silhouette de fond translucide (toujours visible)
                TomatoBodyShape()
                    .fill(Color.primary.opacity(0.08))

                // 2. Remplissage progressif de bas en haut
                TomatoBodyShape()
                    .fill(activeFillColor)
                    .mask(
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            Rectangle()
                                .frame(height: bodyHeight * fillRatio)
                        }
                    )

                // 3. Reflet courbe discret en haut à gauche
                Ellipse()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: 14, height: 6.5)
                    .rotationEffect(.degrees(-26))
                    .offset(x: -15, y: -11)

                // 4. Contour fin pour une finition nette sur tous les fonds
                TomatoBodyShape()
                    .stroke(
                        (isActiveSession ? activeFillColor : Color.primary).opacity(0.28),
                        lineWidth: 1.25
                    )
            }
            .frame(width: bodyWidth, height: bodyHeight)
            .offset(y: 11)

            // Calice à feuilles et tige au sommet
            TomatoCalyxShape()
                .fill(Self.stemGreen)
                .frame(width: 34, height: 18)
        }
        .frame(width: 74, height: 70)
        .scaleEffect(isCompleted ? 1.07 : 1.0)
    }
}

/// Silhouette organique de tomate (légèrement rebondie et creusée au sommet)
private struct TomatoBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        let midX = rect.midX

        // Départ dans le léger creux sous le pédoncule
        path.move(to: CGPoint(x: midX, y: rect.minY + h * 0.08))

        // Épaule et flanc droits
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + h * 0.48),
            control1: CGPoint(x: midX + w * 0.28, y: rect.minY - h * 0.04),
            control2: CGPoint(x: rect.maxX, y: rect.minY + h * 0.16)
        )

        // Base droite jusqu'au pôle inférieur
        path.addCurve(
            to: CGPoint(x: midX, y: rect.maxY),
            control1: CGPoint(x: rect.maxX, y: rect.minY + h * 0.82),
            control2: CGPoint(x: midX + w * 0.26, y: rect.maxY)
        )

        // Base gauche remontant vers le flanc gauche
        path.addCurve(
            to: CGPoint(x: rect.minX, y: rect.minY + h * 0.48),
            control1: CGPoint(x: midX - w * 0.26, y: rect.maxY),
            control2: CGPoint(x: rect.minX, y: rect.minY + h * 0.82)
        )

        // Épaule gauche rejoignant le creux supérieur
        path.addCurve(
            to: CGPoint(x: midX, y: rect.minY + h * 0.08),
            control1: CGPoint(x: rect.minX, y: rect.minY + h * 0.16),
            control2: CGPoint(x: midX - w * 0.28, y: rect.minY - h * 0.04)
        )

        path.closeSubpath()
        return path
    }
}

private struct TomatoCalyxShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let midX = rect.midX
        let baseY = rect.maxY * 0.68

        // Tige centrale légèrement inclinée
        path.move(to: CGPoint(x: midX - 1.6, y: baseY))
        path.addLine(to: CGPoint(x: midX - 0.8, y: rect.minY))
        path.addLine(to: CGPoint(x: midX + 1.8, y: rect.minY + 0.5))
        path.addLine(to: CGPoint(x: midX + 1.6, y: baseY))

        // Feuille droite étalée
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY * 0.88))
        path.addLine(to: CGPoint(x: midX + 3.5, y: rect.maxY * 0.92))

        // Feuille centrale tombante
        path.addLine(to: CGPoint(x: midX, y: rect.maxY))

        // Feuille gauche tombante et étalée
        path.addLine(to: CGPoint(x: midX - 3.5, y: rect.maxY * 0.92))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY * 0.88))
        path.closeSubpath()
        return path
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

        struct RawMatch {
            let level: Int
            let title: String
            let lineRange: NSRange
            let titleRange: NSRange
        }

        var rawMatches: [RawMatch] = []
        for match in matches {
            let matchRange = match.range
            if codeBlocks.contains(where: { NSIntersectionRange($0, matchRange).length > 0 }) {
                continue
            }

            let level = match.range(at: 1).length
            let rawTitleRange = match.range(at: 3)
            let rawTitle = nsText.substring(with: rawTitleRange)
            let cleanedTitle = cleanHeadingTitle(rawTitle)
            let displayTitle = cleanedTitle.isEmpty ? "Titre sans nom" : cleanedTitle
            let lineRange = nsText.lineRange(for: matchRange)

            rawMatches.append(
                RawMatch(
                    level: level,
                    title: displayTitle,
                    lineRange: lineRange,
                    titleRange: rawTitleRange
                )
            )
        }

        var nodes: [ValentineHeadingNode] = []
        var occurrenceCounter: [String: Int] = [:]

        for i in 0..<rawMatches.count {
            let current = rawMatches[i]
            let sectionStart = current.lineRange.location

            var sectionEnd = nsText.length
            for j in (i + 1)..<rawMatches.count {
                if rawMatches[j].level <= current.level {
                    sectionEnd = rawMatches[j].lineRange.location
                    break
                }
            }

            let signature = "\(current.level):\(current.title)"
            let count = (occurrenceCounter[signature] ?? 0) + 1
            occurrenceCounter[signature] = count

            nodes.append(
                ValentineHeadingNode(
                    id: "h-\(current.level)-\(count)-\(current.title)",
                    level: current.level,
                    title: current.title,
                    range: current.lineRange,
                    titleRange: current.titleRange,
                    sectionRange: NSRange(location: sectionStart, length: max(0, sectionEnd - sectionStart)),
                    children: []
                )
            )
        }

        return nodes
    }

    enum SectionDropPosition {
        case before
        case after
    }

    struct SectionMoveResult {
        let updatedText: String
        let newCaretLocation: Int
    }

    static func movingSection(
        source: ValentineHeadingNode,
        target: ValentineHeadingNode,
        position: SectionDropPosition,
        in text: String
    ) -> SectionMoveResult? {
        guard source.id != target.id else { return nil }

        let nsText = text as NSString
        let srcRange = source.sectionRange
        let tgtRange = target.sectionRange

        guard NSMaxRange(srcRange) <= nsText.length,
              NSMaxRange(tgtRange) <= nsText.length else { return nil }

        // Interdire le dépôt d'un titre à l'intérieur de sa propre sous-arborescence
        if NSIntersectionRange(srcRange, tgtRange).length > 0 {
            return nil
        }

        let rawInsertIndex = (position == .before) ? tgtRange.location : NSMaxRange(tgtRange)
        guard rawInsertIndex != srcRange.location && rawInsertIndex != NSMaxRange(srcRange) else {
            return nil
        }

        var extracted = nsText.substring(with: srcRange)
        let mutable = NSMutableString(string: text)

        if !extracted.hasSuffix("\n") && rawInsertIndex < nsText.length {
            extracted += "\n"
        }

        let titleOffsetInSection = max(0, source.titleRange.location - srcRange.location)
        let newCaretLocation: Int

        if rawInsertIndex > srcRange.location {
            let needsLeadingNewline = (rawInsertIndex == nsText.length) && !text.hasSuffix("\n")
            let payload = needsLeadingNewline ? ("\n" + extracted) : extracted
            mutable.insert(payload, at: rawInsertIndex)
            mutable.deleteCharacters(in: srcRange)

            let finalSectionStart = rawInsertIndex - srcRange.length + (needsLeadingNewline ? 1 : 0)
            newCaretLocation = finalSectionStart + titleOffsetInSection
        } else {
            mutable.deleteCharacters(in: srcRange)
            mutable.insert(extracted, at: rawInsertIndex)
            newCaretLocation = rawInsertIndex + titleOffsetInSection
        }

        return SectionMoveResult(
            updatedText: mutable as String,
            newCaretLocation: newCaretLocation
        )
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
