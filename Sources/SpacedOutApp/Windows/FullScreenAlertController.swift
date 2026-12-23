import AppKit
import SpacedOutCore
import SwiftUI

final class FullScreenAlertPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class FullScreenAlertController {
    private let coordinator: AppCoordinator
    private var windows: [FullScreenAlertPanel] = []
    private var closingWindows: [FullScreenAlertPanel] = []
    private var localKeyMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var keyboardGuard = AlertKeyboardActivationGuard()
    private var keyboardGuardAlertID: UUID?

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    func showOrUpdate() {
        guard coordinator.currentAlertItem != nil else {
            keyboardGuardAlertID = nil
            dismissAll()
            return
        }

        let alertID = coordinator.currentAlertItem?.id
        if windows.isEmpty {
            buildWindowsForAllScreens()
            installKeyMonitor()
            observeScreenChanges()
        }
        if let alertID, keyboardGuardAlertID != alertID {
            keyboardGuardAlertID = alertID
            keyboardGuard.present(alertID: alertID, at: Date())
        }
    }

    func dismissAll() {
        removeKeyMonitor()
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }

        guard !windows.isEmpty else { return }
        closingWindows.append(contentsOf: windows)
        windows.removeAll()

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            for window in closingWindows {
                window.animator().alphaValue = 0
            }
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                for window in self.closingWindows {
                    window.orderOut(nil)
                    window.close()
                }
                self.closingWindows.removeAll()
            }
        })
    }

    private func buildWindowsForAllScreens() {
        // One card per connected display (see AlertPlacementPolicy). Every display gets a card.
        let screens = NSScreen.screens
        let displays = screens.map { screen in
            AlertDisplayArea(
                x: screen.visibleFrame.minX,
                y: screen.visibleFrame.minY,
                width: screen.visibleFrame.width,
                height: screen.visibleFrame.height
            )
        }
        let cardFrames = AlertPlacementPolicy.cardFrames(for: displays)
        guard !cardFrames.isEmpty else { return }

        let appearance = SpacedTheme.nsAppearance(for: coordinator.engine.settings.themeMode)
        var created: [FullScreenAlertPanel] = []

        for (index, placed) in cardFrames.enumerated() {
            let cardFrame = NSRect(x: placed.x, y: placed.y, width: placed.width, height: placed.height)
            let panel = FullScreenAlertPanel(
                contentRect: cardFrame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.setFrame(cardFrame, display: false)
            panel.level = .floating
            panel.isFloatingPanel = true
            panel.becomesKeyOnlyIfNeeded = index != 0
            panel.ignoresMouseEvents = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.worksWhenModal = true
            panel.appearance = appearance
            panel.alphaValue = 0

            let view = FullScreenAlertView(isPrimaryDisplay: index == 0)
                .environment(coordinator)
            panel.contentView = NSHostingView(rootView: view)
            panel.orderFrontRegardless()
            if index == 0 {
                panel.makeKeyAndOrderFront(nil)
            }
            created.append(panel)
        }

        windows = created

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.24
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for window in created {
                window.animator().alphaValue = 1
            }
        }
    }

    private func observeScreenChanges() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.coordinator.currentAlertItem != nil else { return }
                for window in self.windows {
                    window.orderOut(nil)
                    window.close()
                }
                self.windows.removeAll()
                self.buildWindowsForAllScreens()
                self.keyboardGuardAlertID = nil
                self.showOrUpdate()
            }
        }
    }

    private func installKeyMonitor() {
        guard localKeyMonitor == nil else { return }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if NSApp.keyWindow?.firstResponder is NSTextView {
                return event
            }
            guard let self, let current = self.coordinator.currentAlertItem else {
                return event
            }

            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard modifiers.isEmpty,
                  [36, 76, 49].contains(event.keyCode) else { return event }
            let shouldActivate = self.keyboardGuard.shouldActivate(
                keyCode: event.keyCode,
                isRepeat: event.isARepeat,
                modifiersAreEmpty: true,
                alertID: current.id,
                now: Date()
            )
            guard shouldActivate else { return nil }
            self.coordinator.resolveAlert(
                id: current.id,
                action: self.coordinator.primaryAlertAction(for: current)
            )
            return nil
        }
    }

    private func removeKeyMonitor() {
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }
}
