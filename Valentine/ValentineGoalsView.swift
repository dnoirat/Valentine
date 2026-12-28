import SwiftUI
import AppKit

struct ValentineGoalsTabView: View {
    let statistics: ValentineDocumentStatistics
    let themeAccentColor: Color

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
                                                    .foregroundStyle(isGoalEnabled && safeTarget > 1 ? themeAccentColor : .secondary)
                                                    .frame(width: 22, height: 22)
                                                    .background(
                                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                            .fill(Color.primary.opacity(0.07))
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(!isGoalEnabled || safeTarget <= 1)

                                            TextField("", text: $targetDraft)
                                                .font(.system(size: 12, weight: .medium))
                                                .monospacedDigit()
                                                .multilineTextAlignment(.trailing)
                                                .padding(.horizontal, 8)
                                                .frame(width: 76, height: 22)
                                                .valentineTextFieldChrome(
                                                    .control,
                                                    isFocused: isTargetFieldFocused,
                                                    isEnabled: isGoalEnabled,
                                                    accentColor: themeAccentColor
                                                )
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
                                                    .foregroundStyle(isGoalEnabled && safeTarget < goalUnit.maxTarget ? themeAccentColor : .secondary)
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
