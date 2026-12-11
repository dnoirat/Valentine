import SwiftUI
import AppKit
import Combine

enum ValentineSettingsTab: String, Hashable {
    case appearance
    case writing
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

    private var activeAccent: Color {
        if typography.backgroundPreset == .system {
            return .accentColor
        }
        return Color(nsColor: typography.snapshot.accentColor)
    }

    private var effectiveColorScheme: ColorScheme {
        _ = systemAppearanceTick
        if let explicitScheme = typography.backgroundPreset.effectiveColorScheme(alwaysUseLight: typography.alwaysUseLightTheme) {
            return explicitScheme
        }
        let match = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
        return match == .darkAqua ? .dark : .light
    }

    var body: some View {
        TabView(selection: $navigation.selectedTab) {
            ValentineAppearanceSettingsTab(typography: typography, accentColor: activeAccent)
                .tabItem {
                    Label("Apparence", systemImage: "paintbrush")
                }
                .tag(ValentineSettingsTab.appearance)

            ValentineWritingSettingsTab(typography: typography, accentColor: activeAccent)
                .tabItem {
                    Label("Écriture", systemImage: "keyboard")
                }
                .tag(ValentineSettingsTab.writing)
        }
        .tint(activeAccent)
        .preferredColorScheme(effectiveColorScheme)
        .onChange(of: typography.backgroundPreset) { _, _ in
            syncSettingsWindowAppearance()
        }
        .onChange(of: typography.alwaysUseLightTheme) { _, _ in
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
        let targetAppearance = typography.backgroundPreset.effectiveAppearance(
            alwaysUseLight: typography.alwaysUseLightTheme
        )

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

// MARK: - NSPopUpButton natif avec contrainte Auto Layout stricte

private struct ValentinePopUpOption<Value: Hashable> {
    enum Entry {
        case item(value: Value, title: String, font: NSFont?, image: NSImage?)
        case separator
    }

    let entry: Entry

    static func item(_ value: Value, title: String, font: NSFont? = nil, image: NSImage? = nil) -> ValentinePopUpOption {
        ValentinePopUpOption(entry: .item(value: value, title: title, font: font, image: image))
    }

    static var separator: ValentinePopUpOption {
        ValentinePopUpOption(entry: .separator)
    }
}

private final class FixedWidthPopUpContainer: NSView {
    let popUpButton = NSPopUpButton(frame: .zero, pullsDown: false)

    init(width: CGFloat) {
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 26))
        popUpButton.translatesAutoresizingMaskIntoConstraints = false
        popUpButton.controlSize = .regular
        popUpButton.font = .systemFont(ofSize: 12)
        popUpButton.lineBreakMode = .byTruncatingTail
        if let cell = popUpButton.cell as? NSPopUpButtonCell {
            cell.arrowPosition = .arrowAtBottom
        }
        addSubview(popUpButton)

        NSLayoutConstraint.activate([
            popUpButton.leadingAnchor.constraint(equalTo: leadingAnchor),
            popUpButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            popUpButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            popUpButton.widthAnchor.constraint(equalToConstant: width)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: frame.width, height: 26)
    }
}

private struct ValentineFixedWidthPopUpButton<Value: Hashable>: NSViewRepresentable {
    @Binding var selection: Value
    let options: [ValentinePopUpOption<Value>]
    let width: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    func makeNSView(context: Context) -> FixedWidthPopUpContainer {
        let container = FixedWidthPopUpContainer(width: width)
        container.popUpButton.target = context.coordinator
        container.popUpButton.action = #selector(Coordinator.selectionChanged(_:))
        rebuildMenu(for: container.popUpButton, coordinator: context.coordinator)
        return container
    }

    func updateNSView(_ nsView: FixedWidthPopUpContainer, context: Context) {
        context.coordinator.selection = $selection
        rebuildMenu(for: nsView.popUpButton, coordinator: context.coordinator)
    }

    private func rebuildMenu(for button: NSPopUpButton, coordinator: Coordinator) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        var indexToValue: [Int: Value] = [:]
        var selectedIndex: Int = -1

        for option in options {
            switch option.entry {
            case .separator:
                menu.addItem(.separator())

            case let .item(value, title, font, image):
                let itemIndex = menu.items.count
                let menuItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                if let font {
                    menuItem.attributedTitle = NSAttributedString(
                        string: title,
                        attributes: [.font: font]
                    )
                }
                if let image {
                    image.isTemplate = false
                    menuItem.image = image
                }
                menu.addItem(menuItem)
                indexToValue[itemIndex] = value
                if value == selection {
                    selectedIndex = itemIndex
                }
            }
        }

        coordinator.indexToValue = indexToValue
        button.menu = menu
        if selectedIndex >= 0 {
            button.selectItem(at: selectedIndex)
        }
    }

    final class Coordinator: NSObject {
        var selection: Binding<Value>
        var indexToValue: [Int: Value] = [:]

        init(selection: Binding<Value>) {
            self.selection = selection
        }

        @objc func selectionChanged(_ sender: NSPopUpButton) {
            let idx = sender.indexOfSelectedItem
            if let value = indexToValue[idx], selection.wrappedValue != value {
                selection.wrappedValue = value
            }
        }
    }
}

// MARK: - Onglet Apparence

private struct ValentineAppearanceSettingsTab: View {
    @ObservedObject var typography: ValentineTypographySettings
    let accentColor: Color

    private let inactiveLabelColor = Color.secondary.opacity(0.6)
    private let tactileSpring = Animation.spring(response: 0.28, dampingFraction: 0.85)
    private let pickerWidth: CGFloat = 200
    private let sizePresets = ValentineFontSizePreset.allCases
    private let spacingPresets = ValentineLineSpacingPreset.allCases
    private let columnWidthPresets = ValentineColumnWidthPreset.allCases
    private let indentPresets = ValentineFirstLineIndentPreset.allCases
    private let backgroundPresets = ValentineBackgroundPreset.allCases
    private let paragraphSpacingPresets = ValentineParagraphSpacingPreset.allCases

    private var isDefaultAppearance: Bool {
        typography.fontFamily == .courierPrime
            && typography.headingFontFamily == .sameAsBody
            && typography.sizePreset == .m
            && typography.lineSpacingPreset == .oneHalf
            && typography.paragraphSpacingPreset == .half
            && typography.columnWidthPreset == .sixtyFour
            && typography.firstLineIndentPreset == .none
            && typography.backgroundPreset == .system
            && !typography.alwaysUseLightTheme
    }

    private var paragraphSpacingIndex: Int {
        paragraphSpacingPresets.firstIndex(of: typography.paragraphSpacingPreset) ?? 1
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

    @MainActor
    private var themeOptions: [ValentinePopUpOption<ValentineBackgroundPreset>] {
        var list: [ValentinePopUpOption<ValentineBackgroundPreset>] = [
            .item(
                .system,
                title: ValentineBackgroundPreset.system.title,
                image: themeSwatchNSImage(for: .system)
            ),
            .separator
        ]
        for preset in backgroundPresets where preset != .system {
            list.append(
                .item(
                    preset,
                    title: preset.title,
                    image: themeSwatchNSImage(for: preset)
                )
            )
        }
        return list
    }

    private var bodyFontOptions: [ValentinePopUpOption<ValentineFontFamily>] {
        ValentineFontFamily.allCases.map { family in
            .item(family, title: family.title, font: family.makeFont(size: 12))
        }
    }

    private var headingFontOptions: [ValentinePopUpOption<ValentineHeadingFontFamily>] {
        var list: [ValentinePopUpOption<ValentineHeadingFontFamily>] = [
            .item(
                .sameAsBody,
                title: ValentineHeadingFontFamily.sameAsBody.title,
                font: typography.fontFamily.makeFont(size: 12)
            ),
            .separator
        ]
        for family in ValentineHeadingFontFamily.allCases where family != .sameAsBody {
            list.append(
                .item(
                    family,
                    title: family.title,
                    font: family.makeFont(
                        size: 12,
                        weight: .regular,
                        bodyFontFamily: typography.fontFamily
                    )
                )
            )
        }
        return list
    }

    var body: some View {
        let indentCount = typography.firstLineIndentCharacters

        VStack(alignment: .leading, spacing: 14) {
            ValentineSettingsCard(title: "COULEURS") {
                HStack {
                    Text("Thème")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)

                    Spacer()

                    ValentineFixedWidthPopUpButton(
                        selection: $typography.backgroundPreset,
                        options: themeOptions,
                        width: pickerWidth
                    )
                    .frame(width: pickerWidth, height: 26)
                }

                Divider()
                    .opacity(0.45)

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Toujours afficher le thème clair")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)
                        Text(
                            typography.backgroundPreset.isRetroTerminal
                                ? "Non applicable sur ce thème"
                                : "Ignorer le mode sombre de macOS"
                        )
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Toggle("", isOn: $typography.alwaysUseLightTheme)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .tint(accentColor)
                        .disabled(typography.backgroundPreset.isRetroTerminal)
                }
                .opacity(typography.backgroundPreset.isRetroTerminal ? 0.55 : 1.0)
            }

            ValentineSettingsCard(title: "TYPOGRAPHIE") {
                HStack {
                    Text("Police du corps")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)

                    Spacer()

                    ValentineFixedWidthPopUpButton(
                        selection: $typography.fontFamily,
                        options: bodyFontOptions,
                        width: pickerWidth
                    )
                    .frame(width: pickerWidth, height: 26)
                }

                HStack {
                    Text("Police des titres")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)

                    Spacer()

                    ValentineFixedWidthPopUpButton(
                        selection: $typography.headingFontFamily,
                        options: headingFontOptions,
                        width: pickerWidth
                    )
                    .frame(width: pickerWidth, height: 26)
                }

                Divider()
                    .opacity(0.45)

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

    @MainActor
    private func themeSwatchNSImage(for preset: ValentineBackgroundPreset) -> NSImage? {
        let swatchView = ZStack {
            if preset == .system {
                HStack(spacing: 0) {
                    Color.white
                    Color(red: 0.118, green: 0.118, blue: 0.125)
                }
            } else if preset == .valentine {
                ZStack {
                    Color(red: 0.969, green: 0.953, blue: 0.910)
                    Circle()
                        .fill(Color(red: 0.85, green: 0.18, blue: 0.16))
                        .frame(width: 5.5, height: 5.5)
                }
            } else if preset == .macintosh1984 {
                ZStack {
                    Color.white
                    Circle()
                        .fill(Color.black)
                        .frame(width: 5.5, height: 5.5)
                }
            } else if preset == .dosBlue {
                ZStack {
                    Color(red: 0.0, green: 0.0, blue: 0.667)
                    Circle()
                        .fill(Color(red: 0.333, green: 1.0, blue: 1.0))
                        .frame(width: 5.5, height: 5.5)
                }
            } else if preset == .wordStar {
                ZStack {
                    Color.black
                    Circle()
                        .fill(Color(white: 0.72))
                        .frame(width: 5.5, height: 5.5)
                }
            } else if preset == .greenPhosphor {
                ZStack {
                    Color(red: 0.020, green: 0.047, blue: 0.024)
                    Circle()
                        .fill(Color(red: 0.200, green: 1.0, blue: 0.400))
                        .frame(width: 5.5, height: 5.5)
                }
            } else if preset == .amberTerminal {
                ZStack {
                    Color(red: 0.059, green: 0.035, blue: 0.008)
                    Circle()
                        .fill(Color(red: 1.0, green: 0.690, blue: 0.0))
                        .frame(width: 5.5, height: 5.5)
                }
            } else {
                preset.swatchColor
            }
        }
        .frame(width: 13, height: 13)
        .clipShape(Circle())
        .overlay(
            Circle()
                .strokeBorder(Color.gray.opacity(0.45), lineWidth: 0.75)
        )
        .padding(1)

        let renderer = SwiftUI.ImageRenderer(content: swatchView)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2.0
        if let nsImage = renderer.nsImage {
            nsImage.isTemplate = false
            return Image(nsImage: nsImage).asNSImage()
        }
        return nil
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

private extension Image {
    func asNSImage() -> NSImage? {
        nil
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
