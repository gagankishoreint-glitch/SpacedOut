import SpacedOutCore
import SwiftUI

struct FullScreenAlertView: View {
    let isPrimaryDisplay: Bool

    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var pulseExpanded = false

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
        let scheme = effectiveColorScheme
        let accent = SpacedTheme.accent(item?.accent ?? .mint, scheme: scheme)
        let inkPrimary = SpacedTheme.inkPrimary(for: scheme)
        let inkSecondary = SpacedTheme.inkSecondary(for: scheme)
        let inkMuted = SpacedTheme.inkMuted(for: scheme)

        ZStack {
            VisualEffectView(
                material: .fullScreenUI,
                blendingMode: .behindWindow,
                state: .active
            )
            .allowsHitTesting(false)

            (scheme == .dark
                ? Color(red: 0.03, green: 0.08, blue: 0.06).opacity(isQuietCountdown ? 0.42 : 0.68)
                : Color(red: 0.88, green: 0.98, blue: 0.92).opacity(isQuietCountdown ? 0.42 : 0.62))
                .ignoresSafeArea()
                .allowsHitTesting(false)

            if let item {
                VStack(spacing: 28) {
                    Spacer()

                    ZStack {
                        Circle()
                            .stroke(accent.opacity(0.20), lineWidth: 2)
                            .frame(width: 112, height: 112)
                            .scaleEffect(pulseExpanded ? 1.18 : 0.94)
                            .opacity(pulseExpanded ? 0.15 : 0.65)

                        Circle()
                            .fill(accent.opacity(scheme == .dark ? 0.18 : 0.14))
                            .frame(width: 80, height: 80)
                            .overlay(
                                Circle().stroke(accent.opacity(0.35), lineWidth: 1.5)
                            )

                        BrandLogoMark(size: 40, color: accent)
                    }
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
                                .background(Capsule().fill(SpacedTheme.chipSurface(for: scheme)))
                        }
                    }

                    Text(item.hasFirstStep ? (item.firstStep ?? item.displayTitle) : item.displayTitle)
                        .font(.system(size: 42, weight: .semibold, design: .rounded))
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
                                    .foregroundStyle(SpacedTheme.overdueCoral(for: scheme))
                            }
                            .font(.system(size: 15, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(inkSecondary)
                        }
                    }

                    if let persistenceError = coordinator.engine.lastPersistenceError {
                        Text("Could not save this action: \(persistenceError)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(SpacedTheme.overdueCoral(for: scheme))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 680)
                    }

                    VStack(spacing: 14) {
                        if isQuietCountdown {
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
                                HStack(spacing: 8) {
                                    Image(systemName: "play.fill")
                                    Text("Start 2 min")
                                }
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 34)
                                .padding(.vertical, 13)
                                .background(Capsule().fill(accent))
                                .shadow(color: accent.opacity(0.28), radius: 12, y: 4)
                            }
                            .buttonStyle(.plain)
                            .contentShape(Capsule())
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
                                HStack(spacing: 8) {
                                    Image(systemName: "checkmark.circle.fill")
                                    Text("Complete")
                                }
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 34)
                                .padding(.vertical, 13)
                                .background(Capsule().fill(accent))
                                .shadow(color: accent.opacity(0.28), radius: 12, y: 4)
                            }
                            .buttonStyle(.plain)
                            .contentShape(Capsule())
                        }

                        if !isQuietCountdown {
                            HStack(spacing: 8) {
                                ForEach([60, 300, 600, 900], id: \.self) { seconds in
                                    Button("+\(seconds / 60)m") {
                                        coordinator.resolveAlert(id: item.id, action: .snooze(seconds: seconds))
                                    }
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(inkMuted)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(SpacedTheme.chipSurface(for: scheme).opacity(0.65)))
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.top, 6)

                    Spacer()

                    if isPrimaryDisplay {
                        Text(isQuietCountdown
                            ? "Return / Enter to Complete · available after 1 second"
                            : (coordinator.offersQuietStart(for: item) ? "Return / Enter to Start 2 min · available after 1 second" : "Return / Enter to Complete · available after 1 second"))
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
}
