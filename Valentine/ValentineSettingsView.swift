import SwiftUI
import AppKit
import Combine

enum ValentineSettingsTab: String, CaseIterable, Hashable {
    case general
    case editor
    case typography

    var title: String {
        switch self {
        case .general:    return "Général"
        case .editor:     return "Éditeur"
        case .typography: return "Typographie"
        }
    }

    var systemImage: String {
        switch self {
        case .general:    return "gearshape"
        case .editor:     return "doc.text"
        case .typography: return "textformat"
        }
    }
}

final class ValentineSettingsNavigation: ObservableObject {
    static let shared = ValentineSettingsNavigation()
    @Published var selectedTab: ValentineSettingsTab = .general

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
            return ValentinePalette.olivettiRed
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
                        withAnimation(.easeOut(duration: 0.16)) {
                            navigation.selectedTab = tab
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(isSelected ? activeAccent : Color.secondary)
                                .frame(height: 18)

                            Text(tab.title)
                                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? activeAccent : Color.secondary)
                                .animation(nil, value: navigation.selectedTab)
                        }
                        .frame(width: 88, height: 48)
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
            .padding(.top, 12)
            .padding(.bottom, 8)

            Divider()
                .opacity(0.45)

            Group {
                switch navigation.selectedTab {
                case .general:
                    ValentineGeneralSettingsTab(typography: typography, accentColor: activeAccent)
                case .editor:
                    ValentineEditorSettingsTab(typography: typography, accentColor: activeAccent)
                case .typography:
                    ValentineTypographySettingsTab(typography: typography, accentColor: activeAccent)
                }
            }
            .animation(nil, value: navigation.selectedTab)

            Spacer(minLength: 0)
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
        .frame(width: 440, height: 560, alignment: .top)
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
// MARK: - Conteneurs et composants partagés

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

private struct ValentineSettingsTickSlider: View {
    let value: Binding<Double>
    let labels: [String]
    let selectedIndex: Int
    let accentColor: Color
    let onSelect: (Int) -> Void

    private let inactiveLabelColor = Color.secondary.opacity(0.6)
    private let tactileSpring = Animation.spring(response: 0.28, dampingFraction: 0.85)
    private let thumbInset: CGFloat = 8.5

    var body: some View {
        let maxIndex = max(1, labels.count - 1)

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
}

private struct ValentineSettingsBlock<Content: View>: View {
    let title: String
    let value: String
    @ViewBuilder let control: () -> Content

    private let tactileSpring = Animation.spring(response: 0.28, dampingFraction: 0.85)

    var body: some View {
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

private struct ValentineSettingsToggleRow: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool
    let accentColor: Color

    var body: some View {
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

            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(accentColor)
        }
    }
}

// MARK: - Onglet Général (Thème + Mise en page)

private struct ValentineGeneralSettingsTab: View {
    @ObservedObject var typography: ValentineTypographySettings
    let accentColor: Color

    private let tactileSpring = Animation.spring(response: 0.28, dampingFraction: 0.85)
    private let spacingPresets = ValentineLineSpacingPreset.allCases
    private let columnWidthPresets = ValentineColumnWidthPreset.allCases
    private let indentPresets = ValentineFirstLineIndentPreset.allCases
    private let paragraphSpacingPresets = ValentineParagraphSpacingPreset.allCases

    private var isDefaultGeneral: Bool {
        typography.themeMode == .automatic
            && typography.lineSpacingPreset == .oneHalf
            && typography.paragraphSpacingPreset == .none
            && typography.columnWidthPreset == .sixtyFour
            && typography.firstLineIndentPreset == .none
            && !typography.isEyeComfortEnabled
    }

    private var spacingIndex: Int {
        spacingPresets.firstIndex(of: typography.lineSpacingPreset) ?? 2
    }

    private var columnWidthIndex: Int {
        columnWidthPresets.firstIndex(of: typography.columnWidthPreset) ?? 2
    }

    private var paragraphSpacingIndex: Int {
        paragraphSpacingPresets.firstIndex(of: typography.paragraphSpacingPreset) ?? 0
    }

    private var indentIndex: Int {
        indentPresets.firstIndex(of: typography.firstLineIndentPreset) ?? 0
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
                
                Divider()
                                    .opacity(0.45)

                                ValentineSettingsToggleRow(
                                    title: "Réduire la fatigue visuelle",
                                    subtitle: "Adoucir légèrement la couleur de fond de l’éditeur",
                                    isOn: $typography.isEyeComfortEnabled,
                                    accentColor: accentColor
                                )
                .padding(.vertical, 2)
                .animation(tactileSpring, value: typography.themeMode)
            }

            ValentineSettingsCard(title: "MISE EN PAGE") {
                ValentineSettingsBlock(
                    title: "Interligne",
                    value: "\(typography.lineSpacingPreset.rawValue) em"
                ) {
                    ValentineSettingsTickSlider(
                        value: spacingIndexBinding,
                        labels: spacingPresets.map(\.rawValue),
                        selectedIndex: spacingIndex,
                        accentColor: accentColor,
                        onSelect: { index in
                            withAnimation(tactileSpring) {
                                typography.lineSpacingPreset = spacingPresets[index]
                            }
                        }
                    )
                }

                ValentineSettingsBlock(
                    title: "Largeur de ligne",
                    value: "\(typography.columnWidthCharacters) car."
                ) {
                    ValentineSettingsTickSlider(
                        value: columnWidthIndexBinding,
                        labels: columnWidthPresets.map(\.label),
                        selectedIndex: columnWidthIndex,
                        accentColor: accentColor,
                        onSelect: { index in
                            withAnimation(tactileSpring) {
                                typography.columnWidthPreset = columnWidthPresets[index]
                            }
                        }
                    )
                }

                ValentineSettingsBlock(
                    title: "Espacement des paragraphes",
                    value: typography.paragraphSpacingPreset == .none
                        ? "0 em"
                        : "\(typography.paragraphSpacingPreset.rawValue) em"
                ) {
                    ValentineSettingsTickSlider(
                        value: paragraphSpacingIndexBinding,
                        labels: paragraphSpacingPresets.map(\.rawValue),
                        selectedIndex: paragraphSpacingIndex,
                        accentColor: accentColor,
                        onSelect: { index in
                            withAnimation(tactileSpring) {
                                typography.paragraphSpacingPreset = paragraphSpacingPresets[index]
                            }
                        }
                    )
                }

                ValentineSettingsBlock(
                    title: "Retrait (alinéa)",
                    value: indentCount == 0 ? "Aucun" : "\(indentCount) car."
                ) {
                    ValentineSettingsTickSlider(
                        value: indentIndexBinding,
                        labels: indentPresets.map(\.label),
                        selectedIndex: indentIndex,
                        accentColor: accentColor,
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
                        typography.themeMode = .automatic
                        typography.lineSpacingPreset = .oneHalf
                        typography.paragraphSpacingPreset = .none
                        typography.columnWidthPreset = .sixtyFour
                        typography.firstLineIndentPreset = .none
                    }
                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "arrow.counterclockwise")
                                            .font(.system(size: 11, weight: .medium))
                                        Text("Réinitialiser")
                                            .font(.system(size: 12, weight: .medium))
                                    }
                                    .foregroundStyle(isDefaultGeneral ? Color.secondary : accentColor)
                                }
                                .disabled(isDefaultGeneral)
                .help("Rétablir les réglages généraux par défaut")
            }
            .padding(.top, 2)
        }
        .padding(20)
    }

    @ViewBuilder
        private func themeSwatch(for mode: ValentineThemeMode, isSelected: Bool) -> some View {
            let lightPaper = Color(nsColor: ValentinePalette.backgroundPair.light)
            let darkSlate = Color(nsColor: ValentinePalette.backgroundPair.dark)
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
}

// MARK: - Onglet Éditeur (Taille de police + Options éditeur)

private struct ValentineEditorSettingsTab: View {
    @ObservedObject var typography: ValentineTypographySettings
    let accentColor: Color

    private let tactileSpring = Animation.spring(response: 0.28, dampingFraction: 0.85)
    private let sizePresets = ValentineFontSizePreset.allCases

    private var isDefaultEditor: Bool {
        typography.sizePreset == .m
            && !typography.isTypewriterScrollingEnabled
            && !typography.isFormattingBarVisible
            && !typography.isRawModeEnabled
            && !typography.isTaskAutoSortEnabled
    }

    private var sizeIndex: Int {
        sizePresets.firstIndex(of: typography.sizePreset) ?? 2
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

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ValentineSettingsCard(title: "POLICES") {
                ValentineSettingsBlock(
                    title: "Taille de police",
                    value: typography.sizePreset.rawValue
                ) {
                    ValentineSettingsTickSlider(
                        value: sizeIndexBinding,
                        labels: sizePresets.map(\.rawValue),
                        selectedIndex: sizeIndex,
                        accentColor: accentColor,
                        onSelect: { index in
                            withAnimation(tactileSpring) {
                                typography.sizePreset = sizePresets[index]
                            }
                        }
                    )
                }
            }

            ValentineSettingsCard(title: "OPTIONS") {
                ValentineSettingsToggleRow(
                    title: "Défilement machine à écrire",
                    subtitle: "Maintenir la ligne active centrée à l’écran (⌘⇧T)",
                    isOn: $typography.isTypewriterScrollingEnabled,
                    accentColor: accentColor
                )

                Divider()
                    .opacity(0.45)

                ValentineSettingsToggleRow(
                    title: "Barre de balisage flottante",
                    subtitle: "Afficher la palette de mise en forme en bas de l’éditeur (⌥⌘B)",
                    isOn: $typography.isFormattingBarVisible,
                    accentColor: accentColor
                )

                Divider()
                    .opacity(0.45)

                ValentineSettingsToggleRow(
                    title: "Mode texte brut",
                    subtitle: "Afficher le fichier Markdown sans mise en forme (⌥⌘R)",
                    isOn: $typography.isRawModeEnabled,
                    accentColor: accentColor
                )

                Divider()
                    .opacity(0.45)

                ValentineSettingsToggleRow(
                    title: "Trier les listes de tâches",
                    subtitle: "Déplacer automatiquement les tâches cochées en bas de liste",
                    isOn: $typography.isTaskAutoSortEnabled,
                    accentColor: accentColor
                )
            }

            HStack {
                Spacer()
                Button {
                    withAnimation(tactileSpring) {
                        typography.sizePreset = .m
                        typography.isTypewriterScrollingEnabled = false
                        typography.isFormattingBarVisible = false
                        typography.isRawModeEnabled = false
                        typography.isTaskAutoSortEnabled = false
                        typography.isEyeComfortEnabled = false
                    }
                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "arrow.counterclockwise")
                                            .font(.system(size: 11, weight: .medium))
                                        Text("Réinitialiser")
                                            .font(.system(size: 12, weight: .medium))
                                    }
                                    .foregroundStyle(isDefaultEditor ? Color.secondary : accentColor)
                                }
                                .disabled(isDefaultEditor)
                .help("Rétablir les réglages de l'éditeur par défaut")
            }
            .padding(.top, 2)
        }
        .padding(20)
    }
}

// MARK: - Onglet Typographie (Substitutions)

private struct ValentineTypographySettingsTab: View {
    @ObservedObject var typography: ValentineTypographySettings
    let accentColor: Color

    private let tactileSpring = Animation.spring(response: 0.28, dampingFraction: 0.85)

    private var isDefaultTypography: Bool {
        !typography.isFrenchQuotesEnabled
            && !typography.isTypographicApostropheEnabled
            && typography.isSmartEllipsisEnabled
            && typography.isSmartEmDashEnabled
            && !typography.isHyphenationEnabled
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ValentineSettingsCard(title: "SUBSTITUTIONS TYPOGRAPHIQUES") {
                ValentineSettingsToggleRow(
                    title: "Guillemets français",
                    subtitle: "Convertir \" en «\u{00A0}…\u{00A0}»",
                    isOn: $typography.isFrenchQuotesEnabled,
                    accentColor: accentColor
                )

                Divider()
                    .opacity(0.45)

                ValentineSettingsToggleRow(
                    title: "Apostrophe typographique",
                    subtitle: "Convertir ' en ’",
                    isOn: $typography.isTypographicApostropheEnabled,
                    accentColor: accentColor
                )

                Divider()
                    .opacity(0.45)

                ValentineSettingsToggleRow(
                    title: "Points de suspension",
                    subtitle: "Convertir ... en …",
                    isOn: $typography.isSmartEllipsisEnabled,
                    accentColor: accentColor
                )

                Divider()
                    .opacity(0.45)

                ValentineSettingsToggleRow(
                    title: "Cadratin et demi-cadratin",
                    subtitle: "Espace après -- (–), --- (—) ou ---- (séparateur)",
                    isOn: $typography.isSmartEmDashEnabled,
                    accentColor: accentColor
                )

                Divider()
                    .opacity(0.45)

                ValentineSettingsToggleRow(
                    title: "Césure automatique",
                    subtitle: "Couper les mots longs en fin de ligne selon la langue du système",
                    isOn: $typography.isHyphenationEnabled,
                    accentColor: accentColor
                )
            }

            HStack {
                Spacer()
                Button {
                    withAnimation(tactileSpring) {
                        typography.isFrenchQuotesEnabled = false
                        typography.isTypographicApostropheEnabled = false
                        typography.isSmartEllipsisEnabled = true
                        typography.isSmartEmDashEnabled = true
                        typography.isHyphenationEnabled = false
                    }
                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "arrow.counterclockwise")
                                            .font(.system(size: 11, weight: .medium))
                                        Text("Réinitialiser")
                                            .font(.system(size: 12, weight: .medium))
                                    }
                                    .foregroundStyle(isDefaultTypography ? Color.secondary : accentColor)
                                }
                                .disabled(isDefaultTypography)
                .help("Rétablir les substitutions typographiques par défaut")
            }
            .padding(.top, 2)
        }
        .padding(20)
    }
}
