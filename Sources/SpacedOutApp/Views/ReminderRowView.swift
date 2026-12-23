import SpacedOutCore
import SwiftUI

struct ReminderRowView: View {
    let item: ReminderItem
    var glassOpacity: Double = 0.78
    var onTogglePause: () -> Void
    var onAdjust: (Int) -> Void
    var onEdit: (String?, Int?, Date?, AccentPreset?, String?, String?) -> Void
    var onPreparePopover: () -> Void
    var onComplete: () -> Void
    var onSkip: () -> Void
    var onSnooze: () -> Void
    var onDelete: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(AppCoordinator.self) private var coordinator
    @State private var isHovered = false
    @State private var isEditingTitle = false
    @State private var draftTitle = ""
    @State private var showEditPopover = false
    @FocusState private var titleFieldFocused: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: timerRefreshInterval)) { context in
            let now = context.date
            let remaining = item.remainingSeconds(at: now)
            let progress = item.progressFraction(at: now)
            let startState = item.startState(at: now)
            let isHelpStarted = startState != .notStarted
            let isQuietCountdown = startState == .quietCountdown
            let isUrgent = item.status == .active && !isHelpStarted && remaining <= 30
            let isPaused = item.status == .paused
            let presentation = item.statePresentation(at: now)

            let ringColor: Color = {
                if isPaused { return SpacedTheme.urgencyAmber(for: colorScheme) }
                if isUrgent { return SpacedTheme.overdueCoral(for: colorScheme) }
                return SpacedTheme.accent(item.accent, scheme: colorScheme)
            }()

            VStack(spacing: 8) {
                HStack(spacing: 11) {
                    if isHelpStarted && isQuietCountdown {
                        Button(action: onTogglePause) {
                            ZStack {
                                Circle().stroke(ringColor.opacity(0.20), lineWidth: 2.5)
                                Circle()
                                    .trim(from: 0, to: progress)
                                    .stroke(SpacedTheme.accent(item.accent, scheme: colorScheme).opacity(0.55), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                Image(systemName: isPaused ? "play.fill" : "pause.fill")
                                    .font(.system(size: 8, weight: .semibold))
                                    .foregroundStyle(isPaused ? ringColor : SpacedTheme.inkMuted(for: colorScheme))
                            }
                            .frame(width: 28, height: 28)
                            .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(isPaused ? "Resume timer" : "Pause timer")
                        .accessibilityLabel(isPaused ? "Resume timer" : "Pause timer")
                        .accessibilityHint(isPaused ? "Continues the countdown" : "Freezes the remaining time")
                        .accessibilityValue(item.accessibilityStateValue(at: now))
                    } else if isHelpStarted {
                        ZStack {
                            Circle().stroke(SpacedTheme.inkMuted(for: colorScheme).opacity(0.18), lineWidth: 2.5)
                            Circle()
                                .trim(from: 0, to: progress)
                                .stroke(SpacedTheme.accent(item.accent, scheme: colorScheme).opacity(0.9), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Image(systemName: "checkmark")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(SpacedTheme.inkMuted(for: colorScheme))
                        }
                        .frame(width: 28, height: 28)
                        .help("In progress")
                    } else {
                        Button(action: onTogglePause) {
                            ZStack {
                                Circle()
                                    .stroke(ringColor.opacity(0.20), lineWidth: 3)
                                Circle()
                                    .trim(from: 0, to: progress)
                                    .stroke(ringColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                    .rotationEffect(.degrees(-90))

                                Image(systemName: isPaused ? "play.fill" : "pause.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(ringColor)
                            }
                            .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .contentShape(Circle())
                        .help(isPaused ? "Resume timer" : "Pause timer")
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        if isEditingTitle {
                            TextField("Reminder title", text: $draftTitle)
                                .textFieldStyle(.plain)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(SpacedTheme.inkPrimary(for: colorScheme))
                                .focused($titleFieldFocused)
                                .onSubmit { commitRename() }
                                .onExitCommand { cancelRename() }
                                .onChange(of: titleFieldFocused) { _, focused in
                                    if !focused && isEditingTitle {
                                        commitRename()
                                    }
                                }
                        } else {
                            HStack(spacing: 5) {
                                Text(isHelpStarted ? (item.firstStep ?? item.displayTitle) : item.displayTitle)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(SpacedTheme.inkPrimary(for: colorScheme))
                                    .lineLimit(1)

                                if item.snoozeCount >= 2 {
                                    Text("Snoozed \(item.snoozeCount)×")
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(SpacedTheme.inkMuted(for: colorScheme))
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                onPreparePopover()
                                draftTitle = item.title
                                isEditingTitle = true
                                Task { @MainActor in
                                    titleFieldFocused = true
                                }
                            }
                            .help("Click to rename, or use Edit below for date & time")
                        }

                        HStack(spacing: 5) {
                            if isPaused {
                                Text(presentation.label)
                                    .foregroundStyle(SpacedTheme.urgencyAmber(for: colorScheme))
                            } else if isHelpStarted {
                                Text(presentation.label)
                                    .foregroundStyle(SpacedTheme.inkMuted(for: colorScheme))
                            } else {
                                Text("\(presentation.label) · ends \(item.formattedTargetDate(relativeTo: now))")
                                    .foregroundStyle(SpacedTheme.inkMuted(for: colorScheme))
                                    .lineLimit(1)
                            }

                            if item.externalReminderID != nil {
                                Image(systemName: "apple.logo")
                                    .font(.system(size: 8.5))
                                    .foregroundStyle(SpacedTheme.inkMuted(for: colorScheme))
                                    .help("Synced to Apple Reminders")
                                    .accessibilityLabel("Synced to Apple Reminders")
                            }

                            if item.externalCalendarEventID != nil {
                                Image(systemName: "calendar")
                                    .font(.system(size: 8.5))
                                    .foregroundStyle(SpacedTheme.inkMuted(for: colorScheme))
                                    .help("Synced to Apple Calendar")
                                    .accessibilityLabel("Synced to Apple Calendar")
                            }
                        }
                        .font(.system(size: 10.5))
                    }

                    Spacer(minLength: 6)

                    Text(isHelpStarted && remaining <= 0 ? "In progress" : item.formattedRemaining(at: now))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(
                            isUrgent
                                ? SpacedTheme.overdueCoral(for: colorScheme)
                                : SpacedTheme.inkPrimary(for: colorScheme)
                        )
                }

                if isQuietCountdown {
                    HStack {
                        Text("A small start is enough for now.")
                            .font(.system(size: 10, weight: .regular))
                            .foregroundStyle(SpacedTheme.inkMuted(for: colorScheme))
                        Spacer()
                        Button("Not now", action: onSnooze)
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(SpacedTheme.inkMuted(for: colorScheme))
                            .help("Reschedule 5 minutes later; the reminder stays open")
                        Button("Skip", action: onSkip)
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .medium))
                            .accessibilityHint("Removes this reminder without marking it complete")
                        Button("Complete", action: onComplete)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }

                if item.status == .active || item.status == .paused || showEditPopover {
                    HStack(spacing: 5) {
                        QuickAdjustPill(label: "-1m", glassOpacity: glassOpacity) { onAdjust(-60) }
                        QuickAdjustPill(label: "+1m", glassOpacity: glassOpacity) { onAdjust(60) }
                        QuickAdjustPill(label: "+5m", glassOpacity: glassOpacity) { onAdjust(300) }

                        if let undoLabel = coordinator.engine.adjustmentUndoLabel(for: item.id) {
                            QuickAdjustPill(label: "Undo", glassOpacity: glassOpacity) {
                                coordinator.engine.undoLastAdjustment(id: item.id)
                            }
                            .accessibilityLabel(undoLabel)
                            .help(undoLabel)
                        }

                        Spacer()

                        Button {
                            onPreparePopover()
                            showEditPopover = true
                        } label: {
                            Label(item.snoozeCount >= 2 || isHelpStarted ? "Adjust plan" : "Edit", systemImage: "pencil")
                                .font(.system(size: 10.5, weight: .medium))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .foregroundStyle(SpacedTheme.inkSecondary(for: colorScheme))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(
                                    Capsule()
                                        .fill(SpacedTheme.chipSurface(for: colorScheme, glassOpacity: glassOpacity))
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(SpacedTheme.hairlineBorder(for: colorScheme, glassOpacity: glassOpacity), lineWidth: 0.7)
                                )
                        }
                        .buttonStyle(.plain)
                        .contentShape(Capsule())
                        .help(item.snoozeCount >= 2 || isHelpStarted
                            ? "Adjust the reminder plan"
                            : "Edit reminder title, duration, or calendar time")

                        Button(action: onSkip) {
                            Label("Skip", systemImage: "forward.end")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .buttonStyle(.plain)
                        .help("Skip without marking complete")

                        Button(action: onComplete) {
                            Label("Complete", systemImage: "checkmark")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(SpacedTheme.accent(.mint, scheme: colorScheme))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(
                                    Capsule()
                                        .fill(SpacedTheme.accent(.mint, scheme: colorScheme).opacity(0.14))
                                )
                        }
                        .buttonStyle(.plain)
                        .contentShape(Capsule())
                        .help("Mark complete now")

                        Button(action: onDelete) {
                            Image(systemName: "trash")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(SpacedTheme.inkMuted(for: colorScheme))
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(SpacedTheme.chipSurface(for: colorScheme, glassOpacity: glassOpacity)))
                        }
                        .buttonStyle(.plain)
                        .contentShape(Circle())
                        .help("Cancel & remove timer")
                        .accessibilityLabel("Cancel and remove timer")
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(SpacedTheme.cardSurface(for: colorScheme, glassOpacity: glassOpacity))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        isUrgent
                            ? SpacedTheme.overdueCoral(for: colorScheme).opacity(0.45)
                            : SpacedTheme.hairlineBorder(for: colorScheme, glassOpacity: glassOpacity),
                        lineWidth: 1
                    )
            )
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.14)) {
                    isHovered = hovering
                }
            }
            .popover(isPresented: $showEditPopover, arrowEdge: .leading) {
                ReminderEditPopover(
                    item: item,
                    scheme: colorScheme,
                    onSave: { newTitle, newDuration, newDate, newAccent, newFirstStep, newPrivateReason in
                        onEdit(newTitle, newDuration, newDate, newAccent, newFirstStep, newPrivateReason)
                        showEditPopover = false
                    },
                    onCancel: {
                        showEditPopover = false
                    }
                )
            }
        }
    }

    private var timerRefreshInterval: TimeInterval {
        coordinator.isWidgetVisible || coordinator.isMenuBarPopoverVisible ? 1 : 60
    }

    private func commitRename() {
        isEditingTitle = false
        onEdit(draftTitle, nil, nil, nil, nil, nil)
    }

    private func cancelRename() {
        isEditingTitle = false
        draftTitle = item.title
    }
}

private struct ReminderEditPopover: View {
    enum EditScheduleMode: String, CaseIterable, Identifiable {
        case duration = "Duration"
        case calendar = "Date & Time"
        var id: String { rawValue }
    }

    let item: ReminderItem
    let scheme: ColorScheme
    let onSave: (String?, Int?, Date?, AccentPreset?, String?, String?) -> Void
    let onCancel: () -> Void

    @State private var title: String
    @State private var mode: EditScheduleMode
    @State private var durationMinutes: Int
    @State private var scheduledDate: Date
    @State private var selectedAccent: AccentPreset
    @State private var initialDurationMinutes: Int
    @State private var initialScheduledDate: Date
    @State private var initialTitle: String
    @State private var initialAccent: AccentPreset
    @State private var firstStep: String
    @State private var privateReason: String
    @State private var privateReasonExpanded: Bool
    @State private var scheduleError: String?

    init(
        item: ReminderItem,
        scheme: ColorScheme,
        onSave: @escaping (String?, Int?, Date?, AccentPreset?, String?, String?) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.item = item
        self.scheme = scheme
        self.onSave = onSave
        self.onCancel = onCancel
        _title = State(initialValue: item.title)
        let remSeconds = max(60, Int(item.remainingSeconds(at: Date()).rounded()))
        let remMinutes = max(1, Int((Double(remSeconds) / 60.0).rounded()))
        _durationMinutes = State(initialValue: remMinutes)
        let safeScheduledDate = max(Date().addingTimeInterval(60), item.targetDate)
        let initialEditMode: EditScheduleMode = remSeconds >= 7200 ? .calendar : .duration
        _scheduledDate = State(initialValue: safeScheduledDate)
        _mode = State(initialValue: initialEditMode)
        _selectedAccent = State(initialValue: item.accent)
        _initialDurationMinutes = State(initialValue: remMinutes)
        _initialScheduledDate = State(initialValue: safeScheduledDate)
        _initialTitle = State(initialValue: item.title)
        _initialAccent = State(initialValue: item.accent)
        _firstStep = State(initialValue: item.firstStep ?? "")
        _privateReason = State(initialValue: item.privateReason ?? "")
        _privateReasonExpanded = State(initialValue: item.privateReason != nil)
    }

    var body: some View {
        let accent = SpacedTheme.accent(selectedAccent, scheme: scheme)

        VStack(alignment: .leading, spacing: 12) {
            Text("Edit Reminder")
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(SpacedTheme.inkPrimary(for: scheme))

            TextField("Reminder title…", text: $title)
                .textFieldStyle(.roundedBorder)
                .onSubmit { saveChanges() }

            Picker("", selection: $mode) {
                ForEach(EditScheduleMode.allCases) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            if mode == .duration {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Remaining:")
                            .font(.system(size: 12))
                            .foregroundStyle(SpacedTheme.inkSecondary(for: scheme))
                        Spacer()
                        Stepper("\(durationMinutes) min", value: $durationMinutes, in: 1...1440)
                            .monospacedDigit()
                            .font(.system(size: 12.5, weight: .medium))
                    }

                    HStack(spacing: 6) {
                        ForEach([5, 10, 15, 25, 45, 60], id: \.self) { mins in
                            Button("\(mins)m") {
                                durationMinutes = mins
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    DatePicker(
                        "Date",
                        selection: $scheduledDate,
                        in: Calendar.current.startOfDay(for: Date())...,
                        displayedComponents: [.date]
                    )
                    .datePickerStyle(.graphical)

                    DatePicker(
                        "Time",
                        selection: $scheduledDate,
                        displayedComponents: [.hourAndMinute]
                    )
                    .font(.system(size: 12))
                }
            }

            TextField("First step (shown when due)", text: $firstStep)
                .textFieldStyle(.roundedBorder)

            Text("Optional · write one small action, such as “open the laptop”.")
                .font(.system(size: 10.5))
                .foregroundStyle(SpacedTheme.inkMuted(for: scheme))
                .fixedSize(horizontal: false, vertical: true)

            DisclosureGroup("Private reason (not shared)", isExpanded: $privateReasonExpanded) {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Why does this matter, or who does it help?", text: $privateReason)
                        .textFieldStyle(.roundedBorder)

                    Text("Stored on this Mac. Shown only in the full-screen alert; never in banners or Apple sync.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(SpacedTheme.inkMuted(for: scheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 6)
            }
            .font(.system(size: 12, weight: .medium))

            if let scheduleError {
                Text(scheduleError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack(spacing: 8) {
                Text("Accent")
                    .font(.system(size: 11.5))
                    .foregroundStyle(SpacedTheme.inkMuted(for: scheme))
                Spacer()
                ForEach(AccentPreset.allCases) { preset in
                    let dotColor = SpacedTheme.accent(preset, scheme: scheme)
                    Button {
                        selectedAccent = preset
                    } label: {
                        Circle()
                            .fill(dotColor)
                            .frame(width: 15, height: 15)
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: selectedAccent == preset ? 2 : 0)
                            )
                            .scaleEffect(selectedAccent == preset ? 1.15 : 1.0)
                    }
                    .buttonStyle(.plain)
                    .help(preset.label)
                }
            }

            Divider()

            HStack {
                Button("Cancel", action: onCancel)
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Save Changes") {
                    saveChanges()
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
        .frame(width: 292)
        .preferredColorScheme(scheme)
    }

    private func saveChanges() {
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleChange = cleanedTitle == initialTitle ? nil : cleanedTitle
        let accentChange = selectedAccent == initialAccent ? nil : selectedAccent
        let cleanedFirstStep = firstStep.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedPrivateReason = privateReason.trimmingCharacters(in: .whitespacesAndNewlines)

        switch mode {
        case .duration:
            let durationChanged = durationMinutes != initialDurationMinutes
            onSave(
                titleChange,
                durationChanged ? durationMinutes * 60 : nil,
                nil,
                accentChange,
                cleanedFirstStep,
                cleanedPrivateReason
            )
        case .calendar:
            let dateChanged = scheduledDate != initialScheduledDate
            if dateChanged && scheduledDate <= Date().addingTimeInterval(15) {
                scheduleError = "Choose a future time at least 15 seconds from now."
                return
            }
            onSave(
                titleChange,
                nil,
                dateChanged ? scheduledDate : nil,
                accentChange,
                cleanedFirstStep,
                cleanedPrivateReason
            )
        }
    }
}

private struct QuickAdjustPill: View {
    let label: String
    var glassOpacity: Double = 0.78
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(SpacedTheme.inkSecondary(for: colorScheme))
                .padding(.horizontal, 7.5)
                .padding(.vertical, 3.5)
                .background(
                    Capsule()
                        .fill(
                            isHovered
                                ? SpacedTheme.cardSurface(for: colorScheme, glassOpacity: glassOpacity)
                                : SpacedTheme.chipSurface(for: colorScheme, glassOpacity: glassOpacity)
                        )
                )
                .overlay(
                    Capsule()
                        .stroke(SpacedTheme.hairlineBorder(for: colorScheme, glassOpacity: glassOpacity), lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
        .contentShape(Capsule())
        .onHover { isHovered = $0 }
    }
}
