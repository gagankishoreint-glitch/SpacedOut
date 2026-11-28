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
        let scheme = effectiveColorScheme
        let accent = SpacedTheme.accent(.mint, scheme: scheme)
        let inkPrimary = SpacedTheme.inkPrimary(for: scheme)
        let inkSecondary = SpacedTheme.inkSecondary(for: scheme)
        let inkMuted = SpacedTheme.inkMuted(for: scheme)

        ZStack {
            VisualEffectView(
                material: .fullScreenUI,
                blendingMode: .behindWindow,
                state: .active
            )

            (scheme == .dark
                ? Color(red: 0.03, green: 0.08, blue: 0.06).opacity(0.68)
                : Color(red: 0.88, green: 0.98, blue: 0.92).opacity(0.62))
                .ignoresSafeArea()

            if let item = coordinator.currentAlertItem {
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
                                : (item.isHelpStartEnabled ? "HELP ME START" : "TIME'S UP")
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

                    Text(item.isHelpStartEnabled ? (item.firstStep ?? item.displayTitle) : item.displayTitle)
                        .font(.system(size: 42, weight: .semibold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(inkPrimary)
                        .frame(maxWidth: 680)

                    if item.isHelpStartEnabled {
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
                        if item.isHelpStartEnabled {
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

                            HStack(spacing: 14) {
                                Button("Later") {
                                    coordinator.resolveAlert(id: item.id, action: .snooze(seconds: 300))
                                }
                                .buttonStyle(.bordered)

                                Button("Already done") {
                                    coordinator.resolveAlert(id: item.id, action: .complete)
                                }
                                .buttonStyle(.bordered)
                            }
                            .tint(inkSecondary)
                        } else {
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
                    }
                    .padding(.top, 6)

                    Spacer()

                    if isPrimaryDisplay {
                        Text(item.isHelpStartEnabled ? "Space / Return to Start 2 min" : "Space / Return to Complete")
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
