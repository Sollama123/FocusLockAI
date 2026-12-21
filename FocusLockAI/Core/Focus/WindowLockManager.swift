import SwiftUI
import AppKit
import Observation
import CoreGraphics
import IOKit.pwr_mgt
import Carbon.HIToolbox

enum WindowLockError: LocalizedError, Equatable {
    case alreadyActive
    case invalidDuration
    case noUsableDisplay
    case noUsableWindow

    var errorDescription: String? {
        switch self {
        case .alreadyActive:
            return "A focus session is already active."

        case .invalidDuration:
            return "Choose a session length between 1 and 240 minutes."

        case .noUsableDisplay:
            return "No usable display is available. Reconnect or wake a display and try again."

        case .noUsableWindow:
            return "The FocusLock window is not available. Reopen FocusLock and try again."
        }
    }
}

enum WorkspaceShortcut {
    case selectMode(TutorMode)
    case toggleScratchpad
    case pasteImage
    case explainSelection
}

/// System-wide ⌃⇧⌘L. The workspace stays on top when another app is frontmost,
/// so a key monitor alone would not hear the emergency shortcut there.
private final class EmergencyHotKey {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action

        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, context in
                if let context {
                    Unmanaged<EmergencyHotKey>.fromOpaque(context)
                        .takeUnretainedValue()
                        .action()
                }
                return noErr
            },
            1,
            &spec,
            Unmanaged.passUnretained(self).toOpaque(),
            &handler
        )

        RegisterEventHotKey(
            UInt32(kVK_ANSI_L),
            UInt32(cmdKey | controlKey | shiftKey),
            EventHotKeyID(signature: 0x464C_4B31, id: 1),
            GetApplicationEventTarget(),
            0,
            &hotKey
        )
    }

    deinit {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
        }

        if let handler {
            RemoveEventHandler(handler)
        }
    }
}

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
    private(set) var isDeepFocus = false

    private(set) var totalSeconds = 0
    private(set) var remainingSeconds = 0

    var showEmergencyExit = false

    @ObservationIgnored
    private var focusWindow: NSWindow?

    @ObservationIgnored
    private var originalWindow: NSWindow?

    @ObservationIgnored
    private var curtains: [NSWindow] = []

    @ObservationIgnored
    private var originalOptions:
        NSApplication.PresentationOptions = []

    @ObservationIgnored
    private var didApplyPresentationOptions = false

    @ObservationIgnored
    private var timer: Timer?

    @ObservationIgnored
    private var eventMonitor: Any?

    @ObservationIgnored
    private var emergencyHotKey: EmergencyHotKey?

    @ObservationIgnored
    private var displayObserver: NSObjectProtocol?

    @ObservationIgnored
    private var assertionID: IOPMAssertionID = 0

    @ObservationIgnored
    private var focusTimer: FocusTimer?

    @ObservationIgnored
    private var generation = FocusSessionGeneration()

    @ObservationIgnored
    private var sessionToken: UInt64?

    @ObservationIgnored
    private var completion: ((Bool, Int) -> Void)?

    @ObservationIgnored
    private var workspaceShortcutHandler:
        ((WorkspaceShortcut) -> Bool)?

    var progress: Double {
        guard let focusTimer else {
            return 0
        }

        return focusTimer.progress
    }

    var focusedSeconds: Int {
        guard let focusTimer else {
            return 0
        }

        return min(
            focusTimer.totalSeconds,
            max(0, Int(focusTimer.focusedSeconds))
        )
    }

    var formattedTime: String {
        let hours = remainingSeconds / 3_600
        let minutes = (remainingSeconds % 3_600) / 60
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
        deepFocus: Bool = false,
        @ViewBuilder content: () -> Content,
        onWorkspaceShortcut: ((WorkspaceShortcut) -> Bool)? = nil,
        onFinish: @escaping (Bool, Int) -> Void
    ) throws {
        guard !isActive else {
            throw WindowLockError.alreadyActive
        }

        guard (1...14_400).contains(duration) else {
            throw WindowLockError.invalidDuration
        }

        guard let screen = Self.usableScreen() else {
            throw WindowLockError.noUsableDisplay
        }

        guard let returnWindow = Self.returnWindow() else {
            throw WindowLockError.noUsableWindow
        }

        let window = FocusWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )

        window.setFrame(screen.frame, display: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = NSColor(FL.canvas)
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
        )

        let token = generation.begin()
        sessionToken = token

        originalWindow = returnWindow
        originalOptions = NSApp.presentationOptions
        didApplyPresentationOptions = false

        totalSeconds = duration
        remainingSeconds = duration
        isActive = true
        isIdle = false
        isDeepFocus = deepFocus
        showEmergencyExit = false

        focusTimer = FocusTimer(
            duration: duration,
            uptime: ProcessInfo.processInfo.systemUptime,
            wall: Date()
        )
        completion = onFinish
        workspaceShortcutHandler = onWorkspaceShortcut
        focusWindow = window

        returnWindow.orderOut(nil)

        NSApp.presentationOptions = [
            .hideDock,
            .hideMenuBar
        ]
        didApplyPresentationOptions = true

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        guard rebuildCurtains(token: token) else {
            rollbackStartupFailure()
            throw WindowLockError.noUsableDisplay
        }

        installDisplayObserver(token: token)
        installKeyboardMonitor(token: token)
        emergencyHotKey = EmergencyHotKey { [weak self] in
            // Deferred: finishing releases the hot key that is calling us.
            Task { @MainActor [weak self] in
                self?.finish(completed: false)
            }
        }

        preventDisplaySleep()
        startTimer(token: token)
    }

    private func rollbackStartupFailure() {
        generation.invalidate()
        sessionToken = nil
        isActive = false
        isIdle = false
        isDeepFocus = false
        showEmergencyExit = false
        completion = nil
        workspaceShortcutHandler = nil
        focusTimer = nil
        cleanupResources()
    }

    private static func usableScreen(
        preferred: NSScreen? = nil
    ) -> NSScreen? {
        let screens = NSScreen.screens.filter {
            $0.frame.width > 0 && $0.frame.height > 0
        }

        guard !screens.isEmpty else {
            return nil
        }

        if let preferred,
           screens.contains(where: { $0 === preferred }) {
            return preferred
        }

        if let main = NSScreen.main,
           let matching = screens.first(where: { $0 === main }) {
            return matching
        }

        return screens.first
    }

    private static func returnWindow() -> NSWindow? {
        if let key = NSApp.keyWindow,
           key.isVisible {
            return key
        }

        if let main = NSApp.mainWindow,
           main.isVisible {
            return main
        }

        return NSApp.windows.first {
            $0.isVisible && $0.canBecomeKey
        }
    }

    private func startTimer(token: UInt64) {
        timer?.invalidate()

        let newTimer = Timer(
            timeInterval: 0.25,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick(token: token)
            }
        }

        RunLoop.main.add(
            newTimer,
            forMode: .common
        )

        timer = newTimer
    }

    private func tick(token: UInt64) {
        guard
            isActive,
            generation.accepts(token, isActive: isActive),
            sessionToken == token
        else {
            return
        }

        guard let window = focusWindow else {
            finish(completed: false)
            return
        }

        guard Self.usableScreen(preferred: window.screen) != nil else {
            finish(completed: false)
            return
        }

        guard var timerState = focusTimer else {
            finish(completed: false)
            return
        }

        let result = timerState.tick(
            uptime: ProcessInfo.processInfo.systemUptime,
            wall: Date(),
            idleSeconds: Self.idleSeconds()
        )

        focusTimer = timerState

        if remainingSeconds != timerState.remainingSeconds {
            remainingSeconds = timerState.remainingSeconds
        }

        if isIdle != timerState.isIdle {
            isIdle = timerState.isIdle
        }

        if result.didComplete {
            finish(completed: true)
            return
        }

        if result.didExpireSafety {
            finish(completed: false)
        }
    }

    private static func idleSeconds() -> TimeInterval {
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

        return eventTypes.map {
            CGEventSource.secondsSinceLastEventType(
                .combinedSessionState,
                eventType: $0
            )
        }.min() ?? 0
    }

    private func installDisplayObserver(token: UInt64) {
        displayObserver =
            NotificationCenter.default.addObserver(
                forName:
                    NSApplication
                        .didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleDisplayChange(token: token)
                }
            }
    }

    private func handleDisplayChange(token: UInt64) {
        guard
            isActive,
            generation.accepts(token, isActive: isActive),
            sessionToken == token
        else {
            return
        }

        guard rebuildCurtains(token: token) else {
            finish(completed: false)
            return
        }
    }

    @discardableResult
    private func rebuildCurtains(token: UInt64) -> Bool {
        guard
            isActive,
            generation.accepts(token, isActive: isActive),
            sessionToken == token
        else {
            return false
        }

        closeCurtains()

        guard
            let window = focusWindow,
            let screen = Self.usableScreen(preferred: window.screen)
        else {
            return false
        }

        window.setFrame(screen.frame, display: true)

        for display in NSScreen.screens {
            guard
                display.frame.width > 0,
                display.frame.height > 0,
                display !== screen
            else {
                continue
            }

            let curtain = NSWindow(
                contentRect: display.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: display
            )

            curtain.setFrame(display.frame, display: false)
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
                rootView: MonitorCurtainView(manager: self)
            )
            curtain.orderFrontRegardless()
            curtains.append(curtain)
        }

        window.makeKeyAndOrderFront(nil)
        return true
    }

    private func closeCurtains() {
        curtains.forEach { curtain in
            curtain.orderOut(nil)
            curtain.contentView = nil
            curtain.close()
        }

        curtains.removeAll()
    }

    private func installKeyboardMonitor(token: UInt64) {
        eventMonitor =
            NSEvent.addLocalMonitorForEvents(
                matching: .keyDown
            ) { [weak self] event in
                guard let self else {
                    return event
                }

                guard
                    self.isActive,
                    self.generation.accepts(
                        token,
                        isActive: self.isActive
                    ),
                    self.sessionToken == token
                else {
                    return event
                }

                let flags =
                    event.modifierFlags.intersection(
                        .deviceIndependentFlagsMask
                    )

                let key =
                    event.charactersIgnoringModifiers?
                        .lowercased()

                // Emergency recovery is intentionally independent of
                // tutor state, dialogs, drafts, and display changes.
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

                if !self.showEmergencyExit,
                   flags == .command,
                   let key,
                   let shortcut = Self.workspaceShortcut(for: key),
                   self.workspaceShortcutHandler?(shortcut) == true {
                    return nil
                }

                return event
            }
    }

    private static func workspaceShortcut(
        for key: String
    ) -> WorkspaceShortcut? {
        switch key {
        case "1":
            return .selectMode(.grade)
        case "2":
            return .selectMode(.quiz)
        case "3":
            return .selectMode(.explain)
        case "4":
            return .selectMode(.feynman)
        case "j":
            return .toggleScratchpad
        case "v":
            return .pasteImage
        case "e":
            return .explainSelection
        default:
            return nil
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
        guard isActive else {
            return
        }

        showEmergencyExit = true
    }

    func finish(completed: Bool) {
        guard isActive else {
            return
        }

        let focused = focusedSeconds

        isActive = false
        isIdle = false
        isDeepFocus = false
        showEmergencyExit = false

        generation.invalidate()
        sessionToken = nil

        let callback = completion
        completion = nil
        workspaceShortcutHandler = nil
        focusTimer = nil

        if completed {
            remainingSeconds = 0
        }

        cleanupResources()

        callback?(completed, focused)
    }

    /// Idempotent cleanup shared by normal completion, emergency recovery,
    /// and startup rollback.
    private func cleanupResources() {
        timer?.invalidate()
        timer = nil

        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }

        if let displayObserver {
            NotificationCenter.default.removeObserver(displayObserver)
            self.displayObserver = nil
        }

        emergencyHotKey = nil
        releaseDisplaySleep()

        if didApplyPresentationOptions {
            NSApp.presentationOptions = originalOptions
            didApplyPresentationOptions = false
        }

        originalOptions = []

        closeCurtains()

        focusWindow?.orderOut(nil)
        focusWindow?.contentView = nil
        focusWindow?.close()
        focusWindow = nil

        if let originalWindow {
            self.originalWindow = nil
            originalWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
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
