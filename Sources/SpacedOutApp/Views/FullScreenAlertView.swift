import SpacedOutCore
import SwiftUI

struct FullScreenAlertView: View {
    let isPrimaryDisplay: Bool

    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var pulseExpanded = false
    @State private var completionResponse = ""
    @State private var completedThrough = ""
    @State private var remainingWork = ""
    @State private var learned = ""
    @State private var nextAdjustment = ""
    @State private var showProgressFields = false
    @State private var responseAccepted = false
    @State private var responseError: String?
    @FocusState private var responseFocused: Bool

    private var effectiveColorScheme: ColorScheme {
        switch coordinator.engine.settings.themeMode {
        case .system: return systemColorScheme
        case .light: return .light
        case .dark: return .dark
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            alertContent(now: context.date)
        }
    }

    @ViewBuilder
    private func alertContent(now: Date) -> some View {
        let item = coordinator.currentAlertItem
        let startState = item?.startState(at: now) ?? .notStarted
        let isQuietCountdown = startState == .quietCountdown
        let accent = Color.accentColor
        let inkPrimary = Color.primary
        let inkSecondary = Color.secondary
        let inkMuted = Color(nsColor: .tertiaryLabelColor)

        ZStack {
            VisualEffectView(
                material: .fullScreenUI,
                blendingMode: .behindWindow,
                state: .active
            )
            .allowsHitTesting(false)

            Color(nsColor: .windowBackgroundColor)
                .opacity(isQuietCountdown ? 0.88 : 0.94)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            if let item {
                VStack(spacing: 24) {
                    Spacer()

                    Image(systemName: "timer")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 56, height: 56)
                        .background(Circle().fill(accent.opacity(0.14)))
                        .overlay(Circle().stroke(accent.opacity(0.35), lineWidth: 1))
                    .onAppear {
                        guard !reduceMotion else { return }
                        withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                            pulseExpanded = true
                        }
                    }

                    HStack(spacing: 8) {
                        Text(
                            coordinator.testPreviewReminder != nil
                                ? "ALERT PREVIEW"
                                : (isQuietCountdown ? "QUIET START" : (item.hasFirstStep ? "HELP ME START" : "DUE NOW"))
                        )
                            .font(.system(size: 12, weight: .bold))
                            .tracking(1.8)
                            .foregroundStyle(accent)

                        if coordinator.activeAlertQueueCount > 1 {
                            Text("1 of \(coordinator.activeAlertQueueCount)")
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(inkSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color(nsColor: .controlBackgroundColor)))
                        }
                    }

                    Text(item.hasFirstStep ? (item.firstStep ?? item.displayTitle) : item.displayTitle)
                        .font(.largeTitle)
                        .fontWeight(.semibold)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(inkPrimary)
                        .frame(maxWidth: 680)

                    if let privateReason = item.privateReason {
                        Text(privateReason)
                            .font(.system(size: 16, weight: .regular).italic())
                            .multilineTextAlignment(.center)
                            .foregroundStyle(inkSecondary)
                            .lineLimit(1)
                            .frame(maxWidth: 640)
                    }

                    if item.snoozeCount >= 2 {
                        Text("Snoozed \(item.snoozeCount)×")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(inkMuted)
                    }

                    if isQuietCountdown {
                        VStack(spacing: 8) {
                            let remaining = item.helpStartRemainingSeconds(at: now) ?? 0
                            ZStack {
                                Circle()
                                    .stroke(accent.opacity(0.14), lineWidth: 3)
                                Circle()
                                    .trim(from: 0, to: min(1, max(0, 1 - remaining / 120)))
                                    .stroke(accent.opacity(0.55), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                Circle()
                                    .stroke(accent.opacity(pulseExpanded ? 0.06 : 0.16), lineWidth: 1)
                                    .scaleEffect(pulseExpanded ? 1.2 : 0.94)
                                Text("2m")
                                    .font(.system(size: 14, weight: .medium, design: .rounded))
                                    .foregroundStyle(inkMuted)
                            }
                            .frame(width: 64, height: 64)

                            Text(item.status == .paused
                                ? "Paused · Starting · \(ReminderItem.formatDuration(Int(ceil(remaining)))) left"
                                : "Starting · \(ReminderItem.formatDuration(Int(ceil(remaining)))) left")
                                .font(.system(size: 13, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(inkMuted)
                        }
                    } else if item.hasFirstStep {
                        VStack(spacing: 5) {
                            Text("For \(item.displayTitle)")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(inkSecondary)
                            Text("Start small. You can adjust the plan at any time.")
                                .font(.system(size: 13))
                                .foregroundStyle(inkMuted)
                        }
                    } else {
                        TimelineView(.periodic(from: .now, by: 1.0)) { context in
                            let elapsedOverdue = item.formattedRemaining(at: context.date)
                            HStack(spacing: 10) {
                                Text("Planned \(ReminderItem.formatDuration(item.durationSeconds))")
                                Text("·")
                                Text(elapsedOverdue == "00:00" ? "Due now" : "\(elapsedOverdue) overdue")
                                    .foregroundStyle(Color.red)
                            }
                            .font(.system(size: 15, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(inkSecondary)
                        }
                    }

                    if let persistenceError = coordinator.engine.lastPersistenceError {
                        Text("Could not save this action: \(persistenceError)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.red)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 680)
                    }

                    VStack(spacing: 14) {
                        if coordinator.testPreviewReminder != nil && isPrimaryDisplay {
                            completionConfirmation(item: item)
                        } else if coordinator.testPreviewReminder != nil {
                            EmptyView()
                        } else if isQuietCountdown {
                            HStack(spacing: 12) {
                                Button {
                                    coordinator.togglePause(id: item.id)
                                } label: {
                                    Label(
                                        item.status == .paused ? "Resume" : "Pause",
                                        systemImage: item.status == .paused ? "play.fill" : "pause.fill"
                                    )
                                }
                                .buttonStyle(.bordered)
                                .accessibilityLabel(item.status == .paused ? "Resume quiet-start countdown" : "Pause quiet-start countdown")
                                .accessibilityHint(item.status == .paused ? "Continues the frozen countdown" : "Freezes the remaining quiet-start time")

                                Button("Not now") {
                                    coordinator.resolveAlert(id: item.id, action: .snooze(seconds: 300))
                                }
                                .buttonStyle(.bordered)

                                Button("Skip") { coordinator.resolveAlert(id: item.id, action: .skip) }
                                    .buttonStyle(.bordered)

                                Button("Complete") {
                                    coordinator.resolveAlert(id: item.id, action: .complete)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(accent.opacity(0.8))
                            }
                        } else if coordinator.offersQuietStart(for: item) {
                            Button {
                                coordinator.resolveAlert(id: item.id, action: .startTwoMinutes)
                            } label: {
                                Label("Start 2 min", systemImage: "play.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .disabled(!coordinator.engine.quietStartQueue.isEmpty)

                            Button("Skip") { coordinator.resolveAlert(id: item.id, action: .skip) }
                                .buttonStyle(.bordered)

                            Button("Complete") {
                                coordinator.resolveAlert(id: item.id, action: .complete)
                            }
                            .buttonStyle(.bordered)

                        } else {
                            Button("Skip") { coordinator.resolveAlert(id: item.id, action: .skip) }
                                .buttonStyle(.bordered)

                            Button {
                                coordinator.resolveAlert(id: item.id, action: .complete)
                            } label: {
                                Label("Complete", systemImage: "checkmark.circle.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                        }

                        if !isQuietCountdown {
                            HStack(spacing: 8) {
                                ForEach([60, 300, 600, 900], id: \.self) { seconds in
                                    Button("+\(seconds / 60)m") {
                                        coordinator.resolveAlert(id: item.id, action: .snooze(seconds: seconds))
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                        }
                    }
                    .padding(.top, 6)

                    Spacer()

                    if isPrimaryDisplay {
                        Text(coordinator.testPreviewReminder != nil
                            ? "Type finished or not finished · Return to continue"
                            : (isQuietCountdown
                                ? "Return / Enter to Complete · available after 1 second"
                                : (coordinator.offersQuietStart(for: item) ? "Return / Enter to Start 2 min · available after 1 second" : "Return / Enter to Complete · available after 1 second")))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(inkMuted)
                            .padding(.bottom, 26)
                    }
                }
                .padding(.horizontal, 32)
            }
        }
        .preferredColorScheme(SpacedTheme.colorScheme(for: coordinator.engine.settings.themeMode))
    }

    @ViewBuilder
    private func completionConfirmation(item: ReminderItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Before leaving, confirm your progress")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.primary)

            Text("Type “finished” or “not finished”. The alert stays in place until you respond.")
                .font(.system(size: 12))
                .foregroundStyle(Color.secondary)

            HStack(spacing: 8) {
                TextField("finished or not finished", text: $completionResponse)
                    .textFieldStyle(.roundedBorder)
                    .focused($responseFocused)
                    .onSubmit {
                        submitCompletionResponse()
                    }

                Button("Continue") {
                    submitCompletionResponse()
                }
                .buttonStyle(.borderedProminent)
                .disabled(completionResponse.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if let responseError {
                Text(responseError)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.red)
            }

            if let focusError = coordinator.focusAccountabilityError {
                Text(focusError)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.red)
            }

            if showProgressFields {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Where did you stop?", text: $completedThrough)
                        .textFieldStyle(.roundedBorder)

                    TextField("What remains?", text: $remainingWork)
                        .textFieldStyle(.roundedBorder)

                    TextField("What did you learn?", text: $learned)
                        .textFieldStyle(.roundedBorder)

                    TextField("What will you change next time?", text: $nextAdjustment)
                        .textFieldStyle(.roundedBorder)

                    Button("Save progress") {
                        saveProgress(item: item)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(
                        completedThrough.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || remainingWork.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || learned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || nextAdjustment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                }
            } else if responseAccepted {
                TextField("What did you learn?", text: $learned)
                    .textFieldStyle(.roundedBorder)

                TextField("What will you change next time?", text: $nextAdjustment)
                    .textFieldStyle(.roundedBorder)

                Button("Complete") {
                    coordinator.completeFocusPreview(
                        learned: learned,
                        nextAdjustment: nextAdjustment
                    )
                    coordinator.resolveAlert(id: item.id, action: .complete)
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    learned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || nextAdjustment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
            }
        }
        .padding(16)
        .frame(maxWidth: 520)
        .background(
            .regularMaterial,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .onAppear {
            resetCompletionConfirmation()
            Task { @MainActor in
                responseFocused = true
            }
        }
        .onChange(of: item.id) { _, _ in
            resetCompletionConfirmation()
        }
    }

    private func submitCompletionResponse() {
        let normalized = completionResponse
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !normalized.isEmpty else {
            responseError = "Type finished or not finished."
            return
        }

        if normalized.contains("not finished")
            || normalized.contains("partial")
            || normalized.contains("blocked") {
            responseAccepted = false
            showProgressFields = true
            responseError = "Tell us where you stopped and what remains."
            return
        }

        if normalized.contains("finished") {
            responseAccepted = true
            showProgressFields = false
            responseError = nil
            return
        }

        responseAccepted = false
        showProgressFields = false
        responseError = "Type finished or not finished."
    }

    private func saveProgress(item: ReminderItem) {
        let completed = completedThrough.trimmingCharacters(in: .whitespacesAndNewlines)
        let remaining = remainingWork.trimmingCharacters(in: .whitespacesAndNewlines)
        let learnedText = learned.trimmingCharacters(in: .whitespacesAndNewlines)
        let adjustmentText = nextAdjustment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !completed.isEmpty,
              !remaining.isEmpty,
              !learnedText.isEmpty,
              !adjustmentText.isEmpty else {
            responseError = "Add where you stopped, what remains, what you learned, and your next adjustment."
            return
        }
        coordinator.saveFocusPreviewProgress(
            completedThrough: completed,
            remaining: remaining,
            learned: learnedText,
            nextAdjustment: adjustmentText
        )
        coordinator.resolveAlert(id: item.id, action: .snooze(seconds: 300))
    }

    private func resetCompletionConfirmation() {
        completionResponse = ""
        completedThrough = ""
        remainingWork = ""
        learned = ""
        nextAdjustment = ""
        showProgressFields = false
        responseAccepted = false
        responseError = nil
    }
}
