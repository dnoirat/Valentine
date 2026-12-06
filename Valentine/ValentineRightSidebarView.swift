import SwiftUI
import AppKit
import Combine
import UserNotifications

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

    private static let commentRegex = try! NSRegularExpression(pattern: #"%%[\s\S]*?%%"#)
    private static let imageRegex = try! NSRegularExpression(pattern: #"!\[([^\]]*)\]\([^)\r\n]+\)"#)
    private static let linkRegex = try! NSRegularExpression(pattern: #"(?<!!)\[([^\]]+)\]\([^)\s]+\)"#)
    private static let headingPrefixRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*#{1,6}[ \t]+"#)
    private static let blockquotePrefixRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*>[ \t]?"#)
    private static let listPrefixRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*(?:[-*+]|\d+\.)[ \t]+"#)
    private static let hrLineRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*([-*_])(?:\s*\1){2,}[ \t]*$"#)
    private static let tableSeparatorRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t]*\|?(?:[ \t]*:?-{3,}:?[ \t]*\|)+[ \t]*$"#)
    private static let inlineMarkersRegex = try! NSRegularExpression(pattern: #"(\*\*\*|___|\*\*|__|~~|==|`)|(?<!~)~(?!~|\s)([^~\n]+?)(?<!~|\s)~(?!~)"#)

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
    static let defaultDuration: TimeInterval = 25 * 60 // 25 minutes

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
    @State private var statistics: ValentineDocumentStatistics = .empty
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

            // Ne déclenche que si l'objectif n'était pas déjà validé
            guard !hasCelebratedCurrentGoal else { return }
            if let previousCount, previousCount >= safeTarget {
                hasCelebratedCurrentGoal = true
                return
            }

            hasCelebratedCurrentGoal = true

            // 1. Retour sonore discret (plus doux que le Pomodoro)
            if let popSound = NSSound(named: NSSound.Name("Pop")) {
                popSound.volume = 0.35
                popSound.play()
            }

            // 2. Onde visuelle subtile sur l'anneau de l'Inspecteur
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
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 14)
                .scrollEdgeEffectStyle(.soft, for: .top)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }

    @ViewBuilder
    private func pomodoroSection(springAnimation: Animation) -> some View {
        let isCompleted = pomodoro.isCompletedAlertVisible
        let statusColor = isCompleted ? Self.goalCompletedGreen : themeAccentColor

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
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .stroke(Color.primary.opacity(0.08), lineWidth: 4)

                        Circle()
                            .trim(from: 0, to: pomodoro.progress)
                            .stroke(
                                statusColor,
                                style: StrokeStyle(lineWidth: 4, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .animation(springAnimation, value: pomodoro.progress)

                        Image(systemName: isCompleted ? "checkmark" : "timer")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(statusColor)
                    }
                    .frame(width: 34, height: 34)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(pomodoro.formattedRemaining)
                            .font(.system(size: 20, weight: .semibold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(isCompleted ? Self.goalCompletedGreen : .primary)

                        Text(pomodoroStatusSubtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 6) {
                        Button {
                                                    withAnimation(springAnimation) {
                                                        pomodoro.toggleStartPause()
                                                    }
                                                } label: {
                                                    Image(systemName: pomodoro.isRunning ? "pause.fill" : "play.fill")
                                                        .font(.system(size: 12, weight: .bold))
                                                        .foregroundStyle(pomodoroButtonIconColor)
                                                        .offset(x: pomodoro.isRunning ? 0 : 0.75)
                                                        .frame(width: 28, height: 28)
                                                        .background(
                                                            Circle()
                                                                .fill(statusColor)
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

                if isCompleted {
                    HStack(spacing: 8) {
                        Image(systemName: "bell.badge.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Self.goalCompletedGreen)

                        Text("Temps écoulé ! Les 25 minutes sont terminées.")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 4)

                        Button("OK") {
                            withAnimation(springAnimation) {
                                pomodoro.reset()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Self.goalCompletedGreen)
                        .controlSize(.mini)
                    }
                    .padding(9)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Self.goalCompletedGreen.opacity(0.14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Self.goalCompletedGreen.opacity(0.35), lineWidth: 1)
                            )
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
        }
    }

    private var pomodoroButtonIconColor: Color {
            if pomodoro.isCompletedAlertVisible {
                return .white
            }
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
            return "Terminé"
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

    // MARK: - Navigation & détection de la section active

    private func navigateToHeading(_ node: ValentineHeadingNode) {
        let maxLen = (text as NSString).length
        let safeTargetLoc = min(max(0, node.titleRange.location), maxLen)
        let safeTargetLen = min(node.titleRange.length, maxLen - safeTargetLoc)
        let targetRange = NSRange(location: safeTargetLoc, length: safeTargetLen)

        caretLocation = safeTargetLoc
        NotificationCenter.default.post(
            name: .valentineNavigateToRange,
            object: NSValue(range: targetRange)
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
            return
        }

        let workItem = DispatchWorkItem {
            let stats = ValentineDocumentStatistics.compute(from: source)
            DispatchQueue.main.async {
                guard self.text == source else { return }
                self.statistics = stats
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
    @ObservedObject private var typography = ValentineTypographySettings.shared
    let node: ValentineHeadingNode
    let depth: Int
    let hasChildren: Bool
    let isExpanded: Bool
    let isActive: Bool
    let onToggleExpand: () -> Void
    let onSelect: () -> Void

    @State private var isHovering = false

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
                        .foregroundStyle(isActive ? rowAccentColor : .primary)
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
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(backgroundColor)
        )
        .onHover { hovering in
            isHovering = hovering
        }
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
            let rawTitleRange = match.range(at: 3)
            let rawTitle = nsText.substring(with: rawTitleRange)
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
                    titleRange: rawTitleRange,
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
