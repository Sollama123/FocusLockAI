import SwiftUI
import AppKit
import Observation
import CoreGraphics
import IOKit.pwr_mgt

private final class FocusWindow: NSWindow {
    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        true
    }
}

@MainActor
@Observable
final class WindowLockManager {

    private(set) var isActive = false
    private(set) var isIdle = false

    private(set) var totalSeconds = 0
    private(set) var remainingSeconds = 0

    var showEmergencyExit = false

    @ObservationIgnored
    private var focusWindow: NSWindow?

    @ObservationIgnored
    private weak var originalWindow: NSWindow?

    @ObservationIgnored
    private var curtains: [NSWindow] = []

    @ObservationIgnored
    private var originalOptions:
        NSApplication.PresentationOptions = []

    @ObservationIgnored
    private var timer: Timer?

    @ObservationIgnored
    private var eventMonitor: Any?

    @ObservationIgnored
    private var displayObserver: NSObjectProtocol?

    @ObservationIgnored
    private var assertionID: IOPMAssertionID = 0

    @ObservationIgnored
    private var lastTick: TimeInterval = 0

    @ObservationIgnored
    private var accumulatedSeconds: Double = 0

    @ObservationIgnored
    private var completion: ((Bool, Int) -> Void)?

    @ObservationIgnored
    private var sessionStart: Date?

    var progress: Double {
        guard totalSeconds > 0 else {
            return 0
        }

        return 1 - Double(remainingSeconds)
            / Double(totalSeconds)
    }

    var formattedTime: String {
        let hours = remainingSeconds / 3_600

        let minutes =
            (remainingSeconds % 3_600) / 60

        let seconds = remainingSeconds % 60

        if hours > 0 {
            return String(
                format: "%02d:%02d:%02d",
                hours,
                minutes,
                seconds
            )
        }

        return String(
            format: "%02d:%02d",
            minutes,
            seconds
        )
    }

    func start<Content: View>(
        duration: Int,
        @ViewBuilder content: () -> Content,
        onFinish: @escaping (Bool, Int) -> Void
    ) {
        guard !isActive, duration > 0 else {
            return
        }

        guard
            let screen = NSApp.keyWindow?.screen
                ?? NSScreen.main
        else {
            return
        }

        originalWindow = NSApp.keyWindow
            ?? NSApp.mainWindow

        originalOptions = NSApp.presentationOptions

        totalSeconds = duration
        remainingSeconds = duration

        accumulatedSeconds = 0

        lastTick = ProcessInfo.processInfo.systemUptime

        sessionStart = Date()

        completion = onFinish

        isActive = true
        isIdle = false
        showEmergencyExit = false

        let window = FocusWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )

        window.setFrame(
            screen.frame,
            display: false
        )

        window.isReleasedWhenClosed = false

        window.backgroundColor = NSColor(
            red: 13 / 255,
            green: 14 / 255,
            blue: 17 / 255,
            alpha: 1
        )

        window.isOpaque = true
        window.hasShadow = false

        window.level = NSWindow.Level(
            rawValue: NSWindow.Level.mainMenu.rawValue + 1
        )

        window.collectionBehavior = [
            .stationary,
            .fullScreenAuxiliary
        ]

        window.isMovable = false

        window.contentView = NSHostingView(
            rootView: content()
                .preferredColorScheme(.dark)
        )

        focusWindow = window

        originalWindow?.orderOut(nil)

        NSApp.presentationOptions = [
            .hideDock,
            .hideMenuBar
        ]

        window.makeKeyAndOrderFront(nil)

        NSApp.activate(ignoringOtherApps: true)

        rebuildCurtains()

        installDisplayObserver()
        installKeyboardMonitor()

        preventDisplaySleep()
        startTimer()
    }

    private func startTimer() {
        timer?.invalidate()

        let newTimer = Timer(
            timeInterval: 0.25,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }

        RunLoop.main.add(
            newTimer,
            forMode: .common
        )

        timer = newTimer
    }

    private func tick() {
        guard isActive else {
            return
        }

        let uptime =
            ProcessInfo.processInfo.systemUptime

        let delta = max(0, uptime - lastTick)

        lastTick = uptime

        let eventTypes: [CGEventType] = [
            .keyDown,
            .keyUp,
            .flagsChanged,
            .mouseMoved,
            .leftMouseDown,
            .rightMouseDown,
            .otherMouseDown,
            .scrollWheel,
            .leftMouseDragged,
            .rightMouseDragged,
            .otherMouseDragged
        ]

        let idleSeconds = eventTypes.map {
            CGEventSource.secondsSinceLastEventType(
                .combinedSessionState,
                eventType: $0
            )
        }.min() ?? 0

        let wasIdle = isIdle

        isIdle = idleSeconds >= 180

        if !isIdle && !wasIdle {
            accumulatedSeconds += min(delta, 2)
        }

        remainingSeconds = max(
            0,
            totalSeconds - Int(accumulatedSeconds)
        )

        if remainingSeconds == 0 {
            finish(completed: true)
            return
        }

        if let sessionStart {
            let maximumWallTime = max(
                Double(totalSeconds) * 2,
                Double(totalSeconds) + 3_600
            )

            if Date().timeIntervalSince(sessionStart)
                >= maximumWallTime {
                finish(completed: false)
            }
        }
    }

    private func installDisplayObserver() {
        displayObserver =
            NotificationCenter.default.addObserver(
                forName:
                    NSApplication
                        .didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in

                Task { @MainActor in
                    self?.rebuildCurtains()
                }
            }
    }

    private func rebuildCurtains() {
        curtains.forEach { window in
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }

        curtains.removeAll()

        guard
            let screen = focusWindow?.screen
                ?? NSScreen.main
        else {
            return
        }

        focusWindow?.setFrame(
            screen.frame,
            display: true
        )

        for display in NSScreen.screens {
            guard display != screen else {
                continue
            }

            let curtain = NSWindow(
                contentRect: display.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: display
            )

            curtain.setFrame(
                display.frame,
                display: false
            )

            curtain.isReleasedWhenClosed = false
            curtain.isOpaque = true
            curtain.hasShadow = false

            curtain.backgroundColor = .black

            curtain.level = .mainMenu

            curtain.collectionBehavior = [
                .stationary,
                .fullScreenAuxiliary
            ]

            curtain.contentView = NSHostingView(
                rootView: MonitorCurtainView(
                    manager: self
                )
            )

            curtain.orderFrontRegardless()

            curtains.append(curtain)
        }

        focusWindow?.makeKeyAndOrderFront(nil)
    }

    private func installKeyboardMonitor() {
        eventMonitor =
            NSEvent.addLocalMonitorForEvents(
                matching: .keyDown
            ) { [weak self] event in

                guard let self, self.isActive else {
                    return event
                }

                let flags =
                    event.modifierFlags.intersection(
                        .deviceIndependentFlagsMask
                    )

                let key =
                    event.charactersIgnoringModifiers?
                        .lowercased()

                if flags.contains([
                    .command,
                    .control,
                    .shift
                ]), key == "l" {
                    self.finish(completed: false)
                    return nil
                }

                if flags == .command,
                   key == "q" || key == "w" {
                    self.showEmergencyExit = true
                    return nil
                }

                if flags == .command,
                   key == "h" || key == "m" {
                    return nil
                }

                return event
            }
    }

    private func preventDisplaySleep() {
        guard assertionID == 0 else {
            return
        }

        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep
                as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "FocusLock study session" as CFString,
            &assertionID
        )

        if result != kIOReturnSuccess {
            assertionID = 0
        }
    }

    private func releaseDisplaySleep() {
        guard assertionID != 0 else {
            return
        }

        IOPMAssertionRelease(assertionID)

        assertionID = 0
    }

    func requestExit() {
        showEmergencyExit = true
    }

    func finish(completed: Bool) {
        guard isActive else {
            return
        }

        let focused = min(
            totalSeconds,
            Int(accumulatedSeconds)
        )

        isActive = false
        isIdle = false
        showEmergencyExit = false

        timer?.invalidate()
        timer = nil

        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }

        if let displayObserver {
            NotificationCenter.default.removeObserver(
                displayObserver
            )

            self.displayObserver = nil
        }

        releaseDisplaySleep()

        NSApp.presentationOptions = originalOptions

        curtains.forEach { curtain in
            curtain.orderOut(nil)
            curtain.contentView = nil
            curtain.close()
        }

        curtains.removeAll()

        focusWindow?.orderOut(nil)
        focusWindow?.contentView = nil
        focusWindow?.close()

        focusWindow = nil

        originalWindow?.makeKeyAndOrderFront(nil)

        let callback = completion

        completion = nil
        sessionStart = nil

        callback?(completed, focused)
    }
}

private struct MonitorCurtainView: View {
    let manager: WindowLockManager

    var body: some View {
        ZStack {
            FL.canvas.ignoresSafeArea()

            VStack(spacing: 22) {
                Image(systemName: "scope")
                    .font(.system(size: 26))
                    .foregroundStyle(
                        FL.accent.opacity(0.5)
                    )

                Text(manager.formattedTime)
                    .font(
                        .system(
                            size: 64,
                            weight: .light,
                            design: .rounded
                        )
                    )
                    .monospacedDigit()
                    .foregroundStyle(
                        FL.primaryText.opacity(0.8)
                    )

                if manager.isIdle {
                    Text("Paused while idle")
                        .foregroundStyle(FL.muted)
                }
            }
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity
        )
    }
}
