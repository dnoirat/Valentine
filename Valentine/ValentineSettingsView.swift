import SwiftUI
import AppKit
import Combine

enum ValentineSettingsTab: String, CaseIterable, Hashable {
    case appearance
    case writing

    var title: String {
        switch self {
        case .appearance: return "Apparence"
        case .writing:    return "Écriture"
        }
    }

    var systemImage: String {
        switch self {
        case .appearance: return "paintbrush"
        case .writing:    return "keyboard"
        }
    }
}

final class ValentineSettingsNavigation: ObservableObject {
    static let shared = ValentineSettingsNavigation()
    @Published var selectedTab: ValentineSettingsTab = .appearance

    private init() {}

    func open(tab: ValentineSettingsTab? = nil) {
        if let tab {
            selectedTab = tab
        }
        NSApp.activate(ignoringOtherApps: true)

        if let existingSettingsWindow = NSApp.windows.first(where: { window in
            guard window.canBecomeKey else { return false }
            let identifier = window.identifier?.rawValue.lowercased() ?? ""
            return identifier.contains("settings") || identifier.contains("preferences")
        }) {
            existingSettingsWindow.makeKeyAndOrderFront(nil)
            return
        }

        if NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) {
            return
        }

        if NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil) {
            return
        }

        if let appMenu = NSApp.mainMenu?.items.first?.submenu,
           let settingsItem = appMenu.items.first(where: {
               $0.keyEquivalent == "," && $0.keyEquivalentModifierMask.contains(.command)
           }),
           let action = settingsItem.action {
            NSApp.sendAction(action, to: settingsItem.target, from: settingsItem)
        }
    }
}

struct ValentineSettingsView: View {
    @ObservedObject private var navigation = ValentineSettingsNavigation.shared
    @ObservedObject private var typography = ValentineTypographySettings.shared
    @State private var systemAppearanceTick: Int = 0
    @Namespace private var tabNamespace

    private var activeAccent: Color {
        _ = systemAppearanceTick
        return ValentinePalette.accent(for: effectiveColorScheme)
    }

    private var effectiveColorScheme: ColorScheme {
        _ = systemAppearanceTick
        if let explicitScheme = typography.effectiveColorScheme {
            return explicitScheme
        }
        let match = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
        return match == .darkAqua ? .dark : .light
    }

    var body: some View {
        VStack(spacing: 0) {
            // Barre d'onglets personnalisée
            HStack(spacing: 8) {
                ForEach(ValentineSettingsTab.allCases, id: \.self) { tab in
                    let isSelected = navigation.selectedTab == tab

                    Button {
                        navigation.selectedTab = tab
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? activeAccent : Color.secondary)

                            Text(tab.title)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? activeAccent : Color.secondary)
                        }
                        .frame(width: 84, height: 48)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(activeAccent.opacity(0.12))
                                    .matchedGeometryEffect(id: "settingsTabPill", in: tabNamespace)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .animation(.easeOut(duration: 0.16), value: navigation.selectedTab)
            .padding(.top, 12)
            .padding(.bottom, 8)

            Divider()
                .opacity(0.45)

            ZStack(alignment: .top) {
                ValentineAppearanceSettingsTab(typography: typography, accentColor: activeAccent)
                    .opacity(navigation.selectedTab == .appearance ? 1 : 0)
                    .allowsHitTesting(navigation.selectedTab == .appearance)
                    .accessibilityHidden(navigation.selectedTab != .appearance)

                ValentineWritingSettingsTab(typography: typography, accentColor: activeAccent)
                    .opacity(navigation.selectedTab == .writing ? 1 : 0)
                    .allowsHitTesting(navigation.selectedTab == .writing)
                    .accessibilityHidden(navigation.selectedTab != .writing)
            }
        }
        .tint(activeAccent)
        .preferredColorScheme(effectiveColorScheme)
        .onChange(of: typography.themeMode) { _, _ in
            syncSettingsWindowAppearance()
        }
        .onReceive(NSApp.publisher(for: \.effectiveAppearance)) { _ in
            systemAppearanceTick &+= 1
            syncSettingsWindowAppearance()
        }
        .onAppear {
            syncSettingsWindowAppearance()
        }
        .frame(width: 440)
    }

    private func syncSettingsWindowAppearance() {
        let targetAppearance = typography.effectiveAppearance

        for window in NSApp.windows where window.canBecomeKey {
            let identifier = window.identifier?.rawValue.lowercased() ?? ""
            if identifier.contains("settings") || identifier.contains("preferences") {
                window.appearance = targetAppearance
            }
        }
    }
}

// MARK: - Conteneur de section cohérent avec les inspecteurs

private struct ValentineSettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
        }
    }
}

// MARK: - Onglet Apparence

private struct ValentineAppearanceSettingsTab: View {
    @ObservedObject var typography: ValentineTypographySettings
    let accentColor: Color

    private let inactiveLabelColor = Color.secondary.opacity(0.6)
    private let tactileSpring = Animation.spring(response: 0.28, dampingFraction: 0.85)
    private let sizePresets = ValentineFontSizePreset.allCases
    private let spacingPresets = ValentineLineSpacingPreset.allCases
    private let columnWidthPresets = ValentineColumnWidthPreset.allCases
    private let indentPresets = ValentineFirstLineIndentPreset.allCases
    private let paragraphSpacingPresets = ValentineParagraphSpacingPreset.allCases

    private var isDefaultAppearance: Bool {
        typography.sizePreset == .m
            && typography.lineSpacingPreset == .oneHalf
            && typography.paragraphSpacingPreset == .none
            && typography.columnWidthPreset == .sixtyFour
            && typography.firstLineIndentPreset == .none
            && typography.themeMode == .automatic
    }

    private var paragraphSpacingIndex: Int {
        paragraphSpacingPresets.firstIndex(of: typography.paragraphSpacingPreset) ?? 0
    }

    private var paragraphSpacingIndexBinding: Binding<Double> {
        Binding(
            get: { Double(paragraphSpacingIndex) },
            set: { newValue in
                let index = min(max(Int(newValue.rounded()), 0), paragraphSpacingPresets.count - 1)
                let targetPreset = paragraphSpacingPresets[index]
                guard targetPreset != typography.paragraphSpacingPreset else { return }
                DispatchQueue.main.async {
                    withAnimation(tactileSpring) {
                        typography.paragraphSpacingPreset = targetPreset
                    }
                }
            }
        )
    }

    private var sizeIndex: Int {
        sizePresets.firstIndex(of: typography.sizePreset) ?? 2
    }

    private var spacingIndex: Int {
        spacingPresets.firstIndex(of: typography.lineSpacingPreset) ?? 2
    }

    private var columnWidthIndex: Int {
        columnWidthPresets.firstIndex(of: typography.columnWidthPreset) ?? 2
    }

    private var indentIndex: Int {
        indentPresets.firstIndex(of: typography.firstLineIndentPreset) ?? 0
    }

    private var sizeIndexBinding: Binding<Double> {
        Binding(
            get: { Double(sizeIndex) },
            set: { newValue in
                let index = min(max(Int(newValue.rounded()), 0), sizePresets.count - 1)
                let targetPreset = sizePresets[index]
                guard targetPreset != typography.sizePreset else { return }
                DispatchQueue.main.async {
                    withAnimation(tactileSpring) {
                        typography.sizePreset = targetPreset
                    }
                }
            }
        )
    }

    private var spacingIndexBinding: Binding<Double> {
        Binding(
            get: { Double(spacingIndex) },
            set: { newValue in
                let index = min(max(Int(newValue.rounded()), 0), spacingPresets.count - 1)
                let targetPreset = spacingPresets[index]
                guard targetPreset != typography.lineSpacingPreset else { return }
                DispatchQueue.main.async {
                    withAnimation(tactileSpring) {
                        typography.lineSpacingPreset = targetPreset
                    }
                }
            }
        )
    }

    private var columnWidthIndexBinding: Binding<Double> {
        Binding(
            get: { Double(columnWidthIndex) },
            set: { newValue in
                let index = min(max(Int(newValue.rounded()), 0), columnWidthPresets.count - 1)
                let targetPreset = columnWidthPresets[index]
                guard targetPreset != typography.columnWidthPreset else { return }
                DispatchQueue.main.async {
                    withAnimation(tactileSpring) {
                        typography.columnWidthPreset = targetPreset
                    }
                }
            }
        )
    }

    private var indentIndexBinding: Binding<Double> {
        Binding(
            get: { Double(indentIndex) },
            set: { newValue in
                let index = min(max(Int(newValue.rounded()), 0), indentPresets.count - 1)
                let targetPreset = indentPresets[index]
                guard targetPreset != typography.firstLineIndentPreset else { return }
                DispatchQueue.main.async {
                    withAnimation(tactileSpring) {
                        typography.firstLineIndentPreset = targetPreset
                    }
                }
            }
        )
    }

    var body: some View {
        let indentCount = typography.firstLineIndentCharacters

        VStack(alignment: .leading, spacing: 14) {
            ValentineSettingsCard(title: "THÈME") {
                HStack(spacing: 24) {
                    ForEach(ValentineThemeMode.allCases) { mode in
                        let isSelected = typography.themeMode == mode

                        Button {
                            withAnimation(tactileSpring) {
                                typography.themeMode = mode
                            }
                        } label: {
                            VStack(spacing: 6) {
                                themeSwatch(for: mode, isSelected: isSelected)

                                Text(mode.label)
                                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? accentColor : .secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
                .animation(tactileSpring, value: typography.themeMode)
            }

            ValentineSettingsCard(title: "TYPOGRAPHIE") {
                settingBlock(
                    title: "Taille de police",
                    value: "\(typography.sizePreset.rawValue) · \(Int(typography.fontSize)) pt"
                ) {
                    tickSlider(
                        value: sizeIndexBinding,
                        labels: sizePresets.map(\.rawValue),
                        selectedIndex: sizeIndex,
                        onSelect: { index in
                            withAnimation(tactileSpring) {
                                typography.sizePreset = sizePresets[index]
                            }
                        }
                    )
                }
            }

            ValentineSettingsCard(title: "MISE EN PAGE") {
                settingBlock(
                    title: "Interligne",
                    value: "\(typography.lineSpacingPreset.rawValue) em"
                ) {
                    tickSlider(
                        value: spacingIndexBinding,
                        labels: spacingPresets.map(\.rawValue),
                        selectedIndex: spacingIndex,
                        onSelect: { index in
                            withAnimation(tactileSpring) {
                                typography.lineSpacingPreset = spacingPresets[index]
                            }
                        }
                    )
                }

                settingBlock(
                    title: "Largeur de ligne",
                    value: "\(typography.columnWidthCharacters) car."
                ) {
                    tickSlider(
                        value: columnWidthIndexBinding,
                        labels: columnWidthPresets.map(\.label),
                        selectedIndex: columnWidthIndex,
                        onSelect: { index in
                            withAnimation(tactileSpring) {
                                typography.columnWidthPreset = columnWidthPresets[index]
                            }
                        }
                    )
                }

                settingBlock(
                    title: "Espacement des paragraphes",
                    value: typography.paragraphSpacingPreset == .none
                        ? "0 em"
                        : "\(typography.paragraphSpacingPreset.rawValue) em"
                ) {
                    tickSlider(
                        value: paragraphSpacingIndexBinding,
                        labels: paragraphSpacingPresets.map(\.rawValue),
                        selectedIndex: paragraphSpacingIndex,
                        onSelect: { index in
                            withAnimation(tactileSpring) {
                                typography.paragraphSpacingPreset = paragraphSpacingPresets[index]
                            }
                        }
                    )
                }

                settingBlock(
                    title: "Retrait (alinéa)",
                    value: indentCount == 0 ? "Aucun" : "\(indentCount) car."
                ) {
                    tickSlider(
                        value: indentIndexBinding,
                        labels: indentPresets.map(\.label),
                        selectedIndex: indentIndex,
                        onSelect: { index in
                            withAnimation(tactileSpring) {
                                typography.firstLineIndentPreset = indentPresets[index]
                            }
                        }
                    )
                }
            }

            HStack {
                Spacer()
                Button {
                    withAnimation(tactileSpring) {
                        typography.resetAppearanceToDefaults()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .medium))
                        Text("Réinitialiser")
                            .font(.system(size: 12, weight: .medium))
                    }
                }
                .disabled(isDefaultAppearance)
                .help("Rétablir les réglages d'apparence par défaut")
            }
            .padding(.top, 2)
        }
        .padding(20)
    }

    @ViewBuilder
    private func themeSwatch(for mode: ValentineThemeMode, isSelected: Bool) -> some View {
        let lightPaper = Color(red: 251.0 / 255.0, green: 243.0 / 255.0, blue: 219.0 / 255.0)
        let darkSlate = Color(red: 16.0 / 255.0, green: 60.0 / 255.0, blue: 72.0 / 255.0)
        let ringColor = isSelected ? ValentinePalette.olivettiRed : Color.primary.opacity(0.18)

        ZStack {
            Circle()
                .strokeBorder(ringColor, lineWidth: isSelected ? 2.2 : 1.0)
                .frame(width: 34, height: 34)

            Group {
                switch mode {
                case .light:
                    Circle()
                        .fill(lightPaper)

                case .dark:
                    Circle()
                        .fill(darkSlate)

                case .automatic:
                    GeometryReader { geo in
                        HStack(spacing: 0) {
                            Rectangle()
                                .fill(lightPaper)
                                .frame(width: geo.size.width / 2)
                            Rectangle()
                                .fill(darkSlate)
                                .frame(width: geo.size.width / 2)
                        }
                    }
                    .clipShape(Circle())
                }
            }
            .frame(width: 26, height: 26)
            .overlay(
                Circle()
                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(0.08), radius: 1.5, x: 0, y: 1)
        }
        .scaleEffect(isSelected ? 1.05 : 1.0)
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

        VStack(spacing: 3) {
            Slider(
                value: value,
                in: 0...Double(maxIndex),
                step: 1
            )
            .tint(accentColor)

            GeometryReader { geometry in
                let usableWidth = max(0, geometry.size.width - (thumbInset * 2))
                ZStack(alignment: .top) {
                    ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                        let isSelected = selectedIndex == index
                        let ratio = CGFloat(index) / CGFloat(maxIndex)
                        let centerX = thumbInset + usableWidth * ratio

                        Text(label)
                            .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? accentColor : inactiveLabelColor)
                            .scaleEffect(isSelected ? 1.06 : 1.0)
                            .fixedSize()
                            .position(x: centerX, y: 7)
                            .animation(tactileSpring, value: selectedIndex)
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
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
                Text(value)
                    .font(.system(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .animation(tactileSpring, value: value)
            }

            control()
        }
    }
}

// MARK: - Onglet Écriture

private struct ValentineWritingSettingsTab: View {
    @ObservedObject var typography: ValentineTypographySettings
    let accentColor: Color

    private let tactileSpring = Animation.spring(response: 0.28, dampingFraction: 0.85)

    private var isDefaultWriting: Bool {
        !typography.isFormattingBarVisible
            && !typography.isTypewriterScrollingEnabled
            && !typography.isTaskAutoSortEnabled
            && !typography.isFrenchQuotesEnabled
            && !typography.isTypographicApostropheEnabled
            && typography.isSmartEllipsisEnabled
            && typography.isSmartEmDashEnabled
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ValentineSettingsCard(title: "ÉDITEUR") {
                toggleRow(
                    title: "Défilement machine à écrire",
                    subtitle: "Maintenir la ligne active centrée à l’écran (⌘⇧T)",
                    isOn: $typography.isTypewriterScrollingEnabled
                )

                Divider()
                    .opacity(0.45)

                toggleRow(
                    title: "Barre de balisage flottante",
                    subtitle: "Afficher la palette de mise en forme en bas de l’éditeur (⌥⌘B)",
                    isOn: $typography.isFormattingBarVisible
                )

                Divider()
                    .opacity(0.45)

                toggleRow(
                    title: "Trier les listes de tâches",
                    subtitle: "Déplacer automatiquement les tâches cochées en bas de liste",
                    isOn: $typography.isTaskAutoSortEnabled
                )
            }

            ValentineSettingsCard(title: "SUBSTITUTIONS TYPOGRAPHIQUES") {
                toggleRow(
                    title: "Guillemets français",
                    subtitle: "Convertir \" en «\u{00A0}…\u{00A0}»",
                    isOn: $typography.isFrenchQuotesEnabled
                )

                Divider()
                    .opacity(0.45)

                toggleRow(
                    title: "Apostrophe typographique",
                    subtitle: "Convertir ' en ’",
                    isOn: $typography.isTypographicApostropheEnabled
                )

                Divider()
                    .opacity(0.45)

                toggleRow(
                    title: "Points de suspension",
                    subtitle: "Convertir ... en …",
                    isOn: $typography.isSmartEllipsisEnabled
                )

                Divider()
                    .opacity(0.45)

                toggleRow(
                    title: "Cadratin et demi-cadratin",
                    subtitle: "Espace après -- (–), --- (—) ou ---- (séparateur)",
                    isOn: $typography.isSmartEmDashEnabled
                )
            }

            HStack {
                Spacer()
                Button {
                    withAnimation(tactileSpring) {
                        typography.resetWritingToDefaults()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .medium))
                        Text("Réinitialiser")
                            .font(.system(size: 12, weight: .medium))
                    }
                }
                .disabled(isDefaultWriting)
                .help("Rétablir les réglages d'écriture par défaut")
            }
            .padding(.top, 2)
        }
        .padding(20)
    }

    @ViewBuilder
    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(accentColor)
        }
    }
}
