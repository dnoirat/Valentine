import SwiftUI
import AppKit
import Combine
import UserNotifications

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

struct ValentineGoalsTabView: View {
    let statistics: ValentineDocumentStatistics
    let themeAccentColor: Color

    @ObservedObject private var typography = ValentineTypographySettings.shared
    @ObservedObject private var pomodoro = ValentinePomodoroTimer.shared
    @State private var targetDraft: String = ""
    @State private var hasCelebratedCurrentGoal: Bool = false
    @State private var goalCelebrationPulse: Bool = false
    @FocusState private var isTargetFieldFocused: Bool

    @Namespace private var goalUnitNamespace

    @AppStorage("valentine.goal.isEnabled") private var isGoalEnabled: Bool = true
    @AppStorage("valentine.goal.unit") private var goalUnitRaw: String = ValentineGoalUnit.words.rawValue
    @AppStorage("valentine.goal.target") private var goalTarget: Int = 1_000

    static let goalCompletedGreen = Color(red: 0.18, green: 0.68, blue: 0.36)

    private static let integerFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter
    }()

    private var goalUnit: ValentineGoalUnit {
        ValentineGoalUnit(rawValue: goalUnitRaw) ?? .words
    }

    var body: some View {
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
        .onAppear {
            syncTargetDraft()
            let initialCount = goalUnit == .words ? statistics.words : statistics.characters
            hasCelebratedCurrentGoal = initialCount >= max(1, goalTarget)
        }
        .onDisappear {
            commitTargetDraft()
        }
        .onChange(of: statistics) { oldStats, newStats in
            let oldCount = goalUnit == .words ? oldStats.words : oldStats.characters
            let newCount = goalUnit == .words ? newStats.words : newStats.characters
            evaluateGoalCompletion(previousCount: oldCount, currentCount: newCount)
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

    // MARK: - Logique des objectifs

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

    private func formattedNumber(_ number: Int) -> String {
        Self.integerFormatter.string(from: NSNumber(value: number)) ?? "\(number)"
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
            ZStack {
                TomatoBodyShape()
                    .fill(Color.primary.opacity(0.08))

                TomatoBodyShape()
                    .fill(activeFillColor)
                    .mask(
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            Rectangle()
                                .frame(height: bodyHeight * fillRatio)
                        }
                    )

                Ellipse()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: 14, height: 6.5)
                    .rotationEffect(.degrees(-26))
                    .offset(x: -15, y: -11)

                TomatoBodyShape()
                    .stroke(
                        (isActiveSession ? activeFillColor : Color.primary).opacity(0.28),
                        lineWidth: 1.25
                    )
            }
            .frame(width: bodyWidth, height: bodyHeight)
            .offset(y: 11)

            TomatoCalyxShape()
                .fill(Self.stemGreen)
                .frame(width: 34, height: 18)
        }
        .frame(width: 74, height: 70)
        .scaleEffect(isCompleted ? 1.07 : 1.0)
    }
}

private struct TomatoBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        let midX = rect.midX

        path.move(to: CGPoint(x: midX, y: rect.minY + h * 0.08))

        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + h * 0.48),
            control1: CGPoint(x: midX + w * 0.28, y: rect.minY - h * 0.04),
            control2: CGPoint(x: rect.maxX, y: rect.minY + h * 0.16)
        )

        path.addCurve(
            to: CGPoint(x: midX, y: rect.maxY),
            control1: CGPoint(x: rect.maxX, y: rect.minY + h * 0.82),
            control2: CGPoint(x: midX + w * 0.26, y: rect.maxY)
        )

        path.addCurve(
            to: CGPoint(x: rect.minX, y: rect.minY + h * 0.48),
            control1: CGPoint(x: midX - w * 0.26, y: rect.maxY),
            control2: CGPoint(x: rect.minX, y: rect.minY + h * 0.82)
        )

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

        path.move(to: CGPoint(x: midX - 1.6, y: baseY))
        path.addLine(to: CGPoint(x: midX - 0.8, y: rect.minY))
        path.addLine(to: CGPoint(x: midX + 1.8, y: rect.minY + 0.5))
        path.addLine(to: CGPoint(x: midX + 1.6, y: baseY))

        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY * 0.88))
        path.addLine(to: CGPoint(x: midX + 3.5, y: rect.maxY * 0.92))

        path.addLine(to: CGPoint(x: midX, y: rect.maxY))

        path.addLine(to: CGPoint(x: midX - 3.5, y: rect.maxY * 0.92))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY * 0.88))
        path.closeSubpath()
        return path
    }
}
