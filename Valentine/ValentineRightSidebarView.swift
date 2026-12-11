import SwiftUI
import AppKit

extension Notification.Name {
    static let valentineHighlightTagOccurrence = Notification.Name("valentineHighlightTagOccurrence")
}

struct ValentineRightSidebarView: View {
    let text: String

    @ObservedObject private var typography = ValentineTypographySettings.shared
    @State private var selectedTab: ValentineRightInspectorTab = .outline
    @State private var headingTree: [ValentineHeadingNode] = []
    @State private var flatHeadings: [ValentineHeadingNode] = []
    @State private var collapsedNodeIDs: Set<String> = []
    @State private var lastParsedHeadingsText: String = ""
    @State private var statistics: ValentineDocumentStatistics = .empty
    @State private var documentTags: [ValentineDocumentTag] = []
    @State private var inspectedRepeatedWord: String?
    @State private var inspectedOccurrenceIndex: Int = 0
    @State private var inspectedTagID: String?
    @State private var inspectedTagOccurrenceIndex: Int = 0
    @State private var caretLocation: Int = 0
    @State private var statisticsWorkItem: DispatchWorkItem?
    @State private var activeHeadingID: String?

    @Namespace private var inspectorTabNamespace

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

    var body: some View {
        VStack(spacing: 0) {
            inspectorTabBar

            switch selectedTab {
            case .outline:
                ValentineOutlineTabView(
                    headingTree: headingTree,
                    activeHeadingID: activeHeadingID,
                    collapsedNodeIDs: $collapsedNodeIDs,
                    onSelect: navigateToHeading(_:),
                    onMove: moveHeadingSection(sourceID:target:position:)
                )
            case .statistics:
                ValentineStatisticsTabView(
                    statistics: statistics,
                    tags: documentTags,
                    themeAccentColor: themeAccentColor,
                    inspectedRepeatedWord: inspectedRepeatedWord,
                    inspectedTagID: inspectedTagID,
                    onSelectRepeatedWord: jumpToNextOccurrence(of:),
                    onSelectTag: jumpToNextOccurrence(ofTag:)
                )
            case .goals:
                ValentineGoalsTabView(
                    statistics: statistics,
                    themeAccentColor: themeAccentColor
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tint(themeAccentColor)
        .inspectorColumnWidth(min: 220, ideal: 260, max: 360)
        .onAppear {
            analyzeDocumentImmediately(from: text)
        }
        .onDisappear {
            statisticsWorkItem?.cancel()
            statisticsWorkItem = nil
        }
        .onChange(of: text) { _, newText in
                    updateHeadingsImmediately(from: newText)
                    scheduleStatisticsAnalysis(from: newText)
                }
                .onReceive(NotificationCenter.default.publisher(for: .valentineEditorSelectionDidChange)) { notification in
                    guard let userInfo = notification.userInfo,
                          let location = userInfo["location"] as? Int,
                          let snapshotText = userInfo["text"] as? String else {
                        return
                    }
                    caretLocation = location
                    updateHeadingsImmediately(from: snapshotText)
                    refreshActiveHeadingID(for: location, in: snapshotText)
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

    // MARK: - Navigation, répétitions, étiquettes & réorganisation

    private func navigateToHeading(_ node: ValentineHeadingNode) {
        let maxLen = (text as NSString).length
        let safeTargetLoc = min(max(0, node.titleRange.location), maxLen)
        let targetRange = NSRange(location: safeTargetLoc, length: 0)

        caretLocation = safeTargetLoc
        refreshActiveHeadingID(for: safeTargetLoc, in: text)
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
        refreshActiveHeadingID(for: targetRange.location, in: text)
        NotificationCenter.default.post(
            name: .valentineNavigateToRange,
            object: NSValue(range: targetRange)
        )
    }

    private func jumpToNextOccurrence(ofTag tag: ValentineDocumentTag) {
        guard !tag.ranges.isEmpty else { return }

        if inspectedTagID == tag.id {
            inspectedTagOccurrenceIndex = (inspectedTagOccurrenceIndex + 1) % tag.ranges.count
        } else {
            inspectedTagID = tag.id
            if let nextAfterCaret = tag.ranges.firstIndex(where: { $0.location >= caretLocation }) {
                inspectedTagOccurrenceIndex = nextAfterCaret
            } else {
                inspectedTagOccurrenceIndex = 0
            }
        }

        let targetRange = tag.ranges[inspectedTagOccurrenceIndex]
        let caretRange = NSRange(location: targetRange.location, length: 0)
        caretLocation = targetRange.location
        refreshActiveHeadingID(for: targetRange.location, in: text)
        NotificationCenter.default.post(
            name: .valentineNavigateToRange,
            object: NSValue(range: caretRange)
        )
        NotificationCenter.default.post(
            name: .valentineHighlightTagOccurrence,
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

    // MARK: - Mise à jour synchrone des titres & calcul différé des statistiques

    private func updateHeadingsImmediately(from source: String) {
        guard source != lastParsedHeadingsText else { return }
        lastParsedHeadingsText = source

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

    private func computeActiveHeadingID(for location: Int, in source: String) -> String? {
            guard !flatHeadings.isEmpty else { return nil }
            let nsSource = source as NSString
            let safeLocation = min(max(0, location), nsSource.length)
            let currentLineRange = nsSource.lineRange(for: NSRange(location: safeLocation, length: 0))
            let lineEndLocation = NSMaxRange(currentLineRange)

            var current: ValentineHeadingNode?
            for heading in flatHeadings {
                if heading.range.location < lineEndLocation && heading.range.location <= safeLocation {
                    current = heading
                } else if heading.range.location <= safeLocation {
                    current = heading
                } else {
                    break
                }
            }
            return current?.id
        }

        private func refreshActiveHeadingID(for location: Int, in source: String) {
            let nextID = computeActiveHeadingID(for: location, in: source)
            if activeHeadingID != nextID {
                activeHeadingID = nextID
            }
        }

    private func scheduleStatisticsAnalysis(from source: String) {
        statisticsWorkItem?.cancel()
        statisticsWorkItem = nil

        if source.isEmpty {
            statistics = .empty
            documentTags = []
            inspectedRepeatedWord = nil
            inspectedOccurrenceIndex = 0
            inspectedTagID = nil
            inspectedTagOccurrenceIndex = 0
            return
        }

        let workItem = DispatchWorkItem {
            let stats = ValentineDocumentStatistics.compute(from: source)
            let extractedTags = ValentineTagExtractor.extractTags(from: source)
            DispatchQueue.main.async {
                guard self.text == source else { return }
                self.statistics = stats
                self.documentTags = extractedTags
                if let inspected = self.inspectedRepeatedWord,
                   !stats.topRepeatedWords.contains(where: { $0.id == inspected }) {
                    self.inspectedRepeatedWord = nil
                    self.inspectedOccurrenceIndex = 0
                }
                if let activeTag = self.inspectedTagID,
                   !extractedTags.contains(where: { $0.id == activeTag }) {
                    self.inspectedTagID = nil
                    self.inspectedTagOccurrenceIndex = 0
                }
            }
        }
        statisticsWorkItem = workItem
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.15, execute: workItem)
    }

    private func analyzeDocumentImmediately(from source: String) {
        statisticsWorkItem?.cancel()
        statisticsWorkItem = nil
        lastParsedHeadingsText = ""
        updateHeadingsImmediately(from: source)
        refreshActiveHeadingID(for: caretLocation, in: source)
        statistics = ValentineDocumentStatistics.compute(from: source)
        documentTags = ValentineTagExtractor.extractTags(from: source)
    }
}
