import SpacedOutCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppCoordinator.self) private var coordinator

    var body: some View {
        TabView {
            GeneralSettingsTab()
                .tabItem {
                    Label("General", systemImage: "slider.horizontal.3")
                }

            AppearanceSettingsTab()
                .tabItem {
                    Label("Appearance", systemImage: "sparkles")
                }

            AlertsSettingsTab()
                .tabItem {
                    Label("Alerts & Sound", systemImage: "bell.badge")
                }

            RemindersDataSettingsTab()
                .tabItem {
                    Label("Sync & System", systemImage: "arrow.triangle.2.circlepath.circle")
                }
        }
        .padding(18)
        .frame(minWidth: 600, maxWidth: .infinity, minHeight: 610, maxHeight: .infinity)
        .preferredColorScheme(SpacedTheme.colorScheme(for: coordinator.engine.settings.themeMode))
    }
}

private struct GeneralSettingsTab: View {
    @Environment(AppCoordinator.self) private var coordinator
    @State private var presetsText: String = ""

    var body: some View {
        Form {
            Section("Workflow Mode") {
                Picker("Display Mode", selection: Binding(
                    get: { coordinator.engine.settings.displayMode },
                    set: { newMode in
                        coordinator.engine.updateSettings { $0.displayMode = newMode }
                        coordinator.applyDisplayMode(newMode)
                    }
                )) {
                    ForEach(DisplayMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)

                Text(coordinator.engine.settings.displayMode.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Quick Presets & Hotkey") {
                LabeledContent("Quick Preset Minutes") {
                    HStack(spacing: 8) {
                        TextField("", text: $presetsText, prompt: Text("5, 10, 15, 25"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 160)
                            .onSubmit { applyPresetsText() }
                        Button("Apply") { applyPresetsText() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }

                Stepper(
                    "Default Dial Duration: \(coordinator.engine.settings.defaultDurationMinutes) min",
                    value: Binding(
                        get: { coordinator.engine.settings.defaultDurationMinutes },
                        set: { val in
                            coordinator.engine.updateSettings { $0.defaultDurationMinutes = val }
                            coordinator.selectedDialMinutes = val
                        }
                    ),
                    in: 1...240
                )

                LabeledContent("Toggle Global Shortcut") {
                    ShortcutRecorderView(
                        currentBinding: coordinator.engine.settings.globalShortcut,
                        onCaptured: { binding in
                            coordinator.updateGlobalShortcut(binding)
                        },
                        onResetDefault: {
                            _ = coordinator.updateGlobalShortcut(.defaultToggleWidget)
                        }
                    )
                }

                if let error = coordinator.lastHotkeyError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("System") {
                Toggle("Launch at Login", isOn: Binding(
                    get: { LaunchAtLoginService.isEnabled },
                    set: { enabled in
                        let ok = LaunchAtLoginService.setEnabled(enabled)
                        coordinator.engine.updateSettings {
                            $0.launchAtLogin = ok ? enabled : false
                        }
                    }
                ))
                .disabled(!LaunchAtLoginService.isAvailableInCurrentBundle)

                if let error = LaunchAtLoginService.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                if !LaunchAtLoginService.isAvailableInCurrentBundle {
                    Text("Launch at Login activates when running the built SpacedOut.app bundle (via make run).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            presetsText = coordinator.engine.settings.quickPresetsMinutes
                .map(String.init)
                .joined(separator: ", ")
        }
    }

    @MainActor
    private func applyPresetsText() {
        var seen = Set<Int>()
        let parsed = presetsText
            .split(whereSeparator: { $0 == "," || $0 == " " })
            .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            .map { max(1, min(999, $0)) }
            .filter { seen.insert($0).inserted }
            .prefix(5)
        let finalPresets = parsed.isEmpty ? [5, 10, 15, 25] : Array(parsed)
        coordinator.engine.updateSettings { $0.quickPresetsMinutes = finalPresets }
        presetsText = finalPresets.map(String.init).joined(separator: ", ")
    }
}

private struct AppearanceSettingsTab: View {
    @Environment(AppCoordinator.self) private var coordinator

    var body: some View {
        Form {
            Section("Theme & Glass") {
                Picker("Theme", selection: Binding(
                    get: { coordinator.engine.settings.themeMode },
                    set: { mode in coordinator.engine.updateSettings { $0.themeMode = mode } }
                )) {
                    ForEach(ThemeMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Widget Size", selection: Binding(
                    get: { coordinator.engine.settings.widgetScale },
                    set: { scale in coordinator.engine.updateSettings { $0.widgetScale = scale } }
                )) {
                    ForEach(WidgetScale.allCases) { scale in
                        Text(scale.title).tag(scale)
                    }
                }

                LabeledContent("Glass Opacity") {
                    HStack(spacing: 8) {
                        Text("Sheer")
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        Slider(
                            value: Binding(
                                get: { coordinator.engine.settings.widgetOpacity },
                                set: { val in coordinator.engine.updateSettings { $0.widgetOpacity = val } }
                            ),
                            in: 0.15...1.0
                        )
                        .labelsHidden()
                        .frame(width: 145)

                        Text("Solid")
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        Text("\(Int((coordinator.engine.settings.widgetOpacity * 100).rounded()))%")
                            .monospacedDigit()
                            .frame(width: 38, alignment: .trailing)
                    }
                }

                Text("Adjusts glass translucency from sheer crystal to solid while keeping text sharp.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Window Behavior") {
                Toggle("Keep Floating Widget Always on Top", isOn: Binding(
                    get: { coordinator.engine.settings.alwaysOnTop },
                    set: { val in coordinator.engine.updateSettings { $0.alwaysOnTop = val } }
                ))

                Toggle("Show App Icon in Dock", isOn: Binding(
                    get: { coordinator.engine.settings.showDockIcon },
                    set: { val in coordinator.engine.updateSettings { $0.showDockIcon = val } }
                ))

                LabeledContent("Widget Screen Placement") {
                    Button("Reset to Top-Right") {
                        coordinator.resetWidgetPosition()
                        coordinator.showFloatingWidget(focusInput: false)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct AlertsSettingsTab: View {
    @Environment(AppCoordinator.self) private var coordinator

    var body: some View {
        Form {
            Section("Alert Intensity") {
                Picker("Alert intensity", selection: Binding(
                    get: { coordinator.engine.settings.alertIntensity },
                    set: { value in coordinator.engine.updateSettings { $0.alertIntensity = value } }
                )) {
                    ForEach(AlertIntensity.allCases.filter(\.isAvailableInCurrentBuild)) { intensity in
                        Text(intensity.title).tag(intensity)
                    }
                }

                Text(coordinator.engine.settings.alertIntensity.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Quiet Start") {
                Picker("Quiet start offer", selection: Binding(
                    get: { coordinator.engine.settings.quietStartMode },
                    set: { value in coordinator.engine.updateSettings { $0.quietStartMode = value } }
                )) {
                    ForEach(QuietStartMode.allCases.filter(\.isAvailableInCurrentBuild)) { mode in
                        Text(mode.title).tag(mode)
                    }
                }

                Text(coordinator.engine.settings.quietStartMode.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Pre-alert") {
                Toggle("Countdown before due time", isOn: Binding(
                    get: { coordinator.engine.settings.preAlertCountdownEnabled },
                    set: { enabled in coordinator.engine.updateSettings { $0.setPreAlertCountdownEnabled(enabled) } }
                ))

                Text("A countdown nudge before the due time. It is separate from alert intensity: banners and the widget behave as set above.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if coordinator.engine.settings.preAlertCountdownEnabled {
                    Stepper(
                        "Pre-Alert Lead Time: \(coordinator.engine.settings.preAlertSeconds)s",
                        value: Binding(
                            get: { coordinator.engine.settings.preAlertSeconds },
                            set: { val in coordinator.engine.updateSettings { $0.preAlertSeconds = val } }
                        ),
                        in: 10...120,
                        step: 5
                    )
                }

                if coordinator.notifications.bannersAuthorized == false {
                    Label("Notifications are off for SpacedOut in System Settings. Due reminders open the SpacedOut widget so they stay visible.", systemImage: "bell.slash")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                if let permissionError = coordinator.notifications.lastPermissionError {
                    Label(permissionError, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                Toggle("Presentation / Call Safe Mode", isOn: Binding(
                    get: { coordinator.engine.settings.presentationSafeMode },
                    set: { val in coordinator.engine.updateSettings { $0.presentationSafeMode = val } }
                ))
                Text("All reminder alerts remain non-blocking native notifications. Safe Mode avoids automatically opening the floating widget.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                LabeledContent("Keyboard Guard Preview") {
                    Button("Test Alert Preview") {
                        coordinator.previewFullScreenAlert()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }

            Section("Audio & Haptics") {
                Toggle("Play Sound on Alert", isOn: Binding(
                    get: { coordinator.engine.settings.soundEnabled },
                    set: { val in coordinator.engine.updateSettings { $0.soundEnabled = val } }
                ))

                LabeledContent("Chime Sound") {
                    HStack(spacing: 8) {
                        Picker("", selection: Binding(
                            get: { coordinator.engine.settings.soundPreset },
                            set: { preset in coordinator.engine.updateSettings { $0.soundPreset = preset } }
                        )) {
                            ForEach(SoundPreset.allCases) { preset in
                                Text(preset.title).tag(preset)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 155)

                        Button("Preview") {
                            coordinator.previewSound(coordinator.engine.settings.soundPreset)
                        }
                        .buttonStyle(.bordered)
                        .disabled(coordinator.engine.settings.soundPreset == .silent)
                    }
                }

                Toggle("Trackpad Haptic Feedback", isOn: Binding(
                    get: { coordinator.engine.settings.hapticsEnabled },
                    set: { val in coordinator.engine.updateSettings { $0.hapticsEnabled = val } }
                ))
            }
        }
        .task { await coordinator.notifications.refreshAuthorizationStatus() }
        .formStyle(.grouped)
    }
}

private struct RemindersDataSettingsTab: View {
    @Environment(AppCoordinator.self) private var coordinator
    @State private var showResetConfirmation = false
    @State private var listNameDraft = ""
    @State private var calendarNameDraft = ""

    var body: some View {
        Form {
            Section("Apple Reminders & Calendar Sync") {
                Toggle("Sync Timers with Apple Reminders", isOn: Binding(
                    get: { coordinator.engine.settings.appleRemindersSyncEnabled },
                    set: { enabled in
                        Task { @MainActor in
                            await coordinator.updateAppleRemindersEnabled(enabled)
                        }
                    }
                ))

                LabeledContent("Reminders Access") {
                    HStack(spacing: 8) {
                        Text(coordinator.remindersSync.authState.label)
                            .foregroundStyle(
                                coordinator.remindersSync.authState == .authorized ? .green : .secondary
                            )
                        if coordinator.remindersSync.authState == .notDetermined {
                            Button("Allow…") {
                                Task { @MainActor in
                                    _ = await coordinator.remindersSync.requestAccess()
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        } else if coordinator.remindersSync.authState == .denied || coordinator.remindersSync.authState == .writeOnly {
                            Button("Open Privacy…") {
                                coordinator.remindersSync.openSystemRemindersPrivacy()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }

                LabeledContent("Reminders List") {
                    HStack(spacing: 8) {
                        TextField("", text: $listNameDraft, prompt: Text("SpacedOut"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 145)
                            .onSubmit { applyListName() }
                        Button("Apply") { applyListName() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }

                Toggle("Sync Scheduled Timers with Apple Calendar", isOn: Binding(
                    get: { coordinator.engine.settings.appleCalendarSyncEnabled },
                    set: { enabled in
                        Task { @MainActor in
                            await coordinator.updateAppleCalendarEnabled(enabled)
                        }
                    }
                ))

                LabeledContent("Calendar Access") {
                    HStack(spacing: 8) {
                        Text(coordinator.remindersSync.calendarAuthState.label)
                            .foregroundStyle(
                                coordinator.remindersSync.calendarAuthState == .authorized ? .green : .secondary
                            )
                        if coordinator.remindersSync.calendarAuthState == .notDetermined {
                            Button("Allow…") {
                                Task { @MainActor in
                                    _ = await coordinator.remindersSync.requestCalendarAccess()
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        } else if coordinator.remindersSync.calendarAuthState == .denied || coordinator.remindersSync.calendarAuthState == .writeOnly {
                            Button("Open Privacy…") {
                                coordinator.remindersSync.openSystemCalendarPrivacy()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }

                LabeledContent("Calendar Name") {
                    HStack(spacing: 8) {
                        TextField("", text: $calendarNameDraft, prompt: Text("SpacedOut"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 145)
                            .onSubmit { applyCalendarName() }
                        Button("Apply") { applyCalendarName() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }

                LabeledContent("Two-Way Sync") {
                    Button("Sync Changes Now") {
                        Task { @MainActor in
                            await coordinator.reconcileAppleSyncNow()
                        }
                    }
                    .buttonStyle(.bordered)
                }

                if let syncError = coordinator.remindersSync.lastSyncError {
                    Text(syncError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Accountability & Screen Time") {
                Toggle("Keep Active Timers Alive Across Crashes & Restarts", isOn: Binding(
                    get: { coordinator.engine.settings.accountabilityWatchdogEnabled },
                    set: { enabled in
                        coordinator.engine.updateSettings { $0.accountabilityWatchdogEnabled = enabled }
                    }
                ))

                LabeledContent("Watchdog Status") {
                    HStack(spacing: 8) {
                        Text(watchdogStatusLabel)
                            .foregroundStyle(
                                coordinator.watchdog.lastError != nil
                                    ? .red
                                    : (coordinator.watchdog.isAgentArmed ? .green : .secondary)
                            )
                        if coordinator.watchdog.lastError != nil {
                            Button("Retry") {
                                coordinator.watchdog.syncState(armed: coordinator.engine.shouldArmWatchdog)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }

                LabeledContent("Apple Screen Time") {
                    Button("Open Screen Time…") {
                        coordinator.openScreenTimeSettings()
                    }
                    .buttonStyle(.bordered)
                }

                LabeledContent("Screen Time Panes") {
                    HStack(spacing: 6) {
                        Button("Always Allowed…") {
                            coordinator.openScreenTimeSettings(subpath: "always-allowed")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button("Downtime…") {
                            coordinator.openScreenTimeSettings(subpath: "downtime")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button("App Limits…") {
                            coordinator.openScreenTimeSettings(subpath: "app-limits")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                Text("Pair focus timers with Screen Time in System Settings (Downtime & App Limits panes require App & Website Activity enabled).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Export & Storage") {
                if let persistenceError = coordinator.engine.lastPersistenceError {
                    Label("Local data could not be saved or loaded: \(persistenceError)", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Picker("Keep history and activity log", selection: Binding(
                    get: { coordinator.engine.settings.dataRetention },
                    set: { newValue in coordinator.engine.updateSettings { $0.dataRetention = newValue } }
                )) {
                    ForEach(DataRetentionPeriod.allCases, id: \.self) { period in
                        Text(period.label).tag(period)
                    }
                }

                Text("Entries older than this are removed from this Mac. Open reminders are never removed. Removed entries cannot be recovered.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text("Reminders, history, and the activity log are stored as plain text in Application Support on this Mac. SpacedOut does not send this file anywhere. Apple Reminders and Calendar sync copies reminder titles and due dates into those apps. Private reasons and first steps are not copied there.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                LabeledContent("Calendar Export (.ics)") {
                    Button("Export Reminders & History…") {
                        coordinator.exportICS()
                    }
                    .buttonStyle(.bordered)
                }

                LabeledContent("User Activity Log (.txt)") {
                    Button("Export Activity Log…") {
                        coordinator.exportActivityLog()
                    }
                    .buttonStyle(.bordered)
                    .disabled(coordinator.engine.activityLog.isEmpty)
                }

                LabeledContent("Reset Local App Data") {
                    Button("Reset Everything", role: .destructive) {
                        showResetConfirmation = true
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            listNameDraft = coordinator.engine.settings.appleRemindersListName
            calendarNameDraft = coordinator.engine.settings.appleCalendarName
        }
        .confirmationDialog(
            "Reset all SpacedOut timers, history, and settings?",
            isPresented: $showResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("Reset Everything", role: .destructive) {
                coordinator.resetAllData()
                listNameDraft = coordinator.engine.settings.appleRemindersListName
                calendarNameDraft = coordinator.engine.settings.appleCalendarName
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes local reminders, history, the activity log, damaged-file backups, and settings. Apple Reminders and Calendar items that SpacedOut created are not removed by this reset.")
        }
    }

    private var watchdogStatusLabel: String {
        if !coordinator.watchdog.isSupportedInCurrentBundle {
            return "Requires .app Bundle (make run)"
        }
        if let error = coordinator.watchdog.lastError {
            return "Error: \(error)"
        }
        if !coordinator.engine.settings.accountabilityWatchdogEnabled {
            return coordinator.watchdog.isAgentArmed ? "Disarming…" : "Disabled"
        }
        if coordinator.engine.shouldArmWatchdog {
            return coordinator.watchdog.isAgentArmed ? "Armed" : "Installing…"
        }
        return coordinator.watchdog.isAgentArmed ? "Disarming…" : "Standby (No Active Timers)"
    }

    @MainActor
    private func applyListName() {
        let trimmed = listNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = trimmed.isEmpty ? "SpacedOut" : trimmed
        listNameDraft = resolved
        coordinator.engine.updateSettings { $0.appleRemindersListName = resolved }
    }

    @MainActor
    private func applyCalendarName() {
        let trimmed = calendarNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = trimmed.isEmpty ? "SpacedOut" : trimmed
        calendarNameDraft = resolved
        coordinator.engine.updateSettings { $0.appleCalendarName = resolved }
    }
}
