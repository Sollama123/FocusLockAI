import SwiftUI
import SwiftData

@main
@MainActor
struct FocusLockAIApp: App {
    @State private var store = StudyStore()

    init() {
        // Hosted unit tests must never show a window or a Dock icon.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            NSApplication.shared.setActivationPolicy(.prohibited)
        }
    }

    var body: some Scene {
        Window(
            "FocusLock AI",
            id: "focuslock-main"
        ) {
            SetupView(store: store)
                .tint(FL.accent)
        }
        .defaultSize(
            width: 1_080,
            height: 820
        )
        .defaultPosition(.center)
        .windowStyle(.hiddenTitleBar)
        .modelContainer(
            for: [
                StudySession.self,
                StudyNote.self,
                Flashcard.self,
                WorkSubmission.self
            ]
        )
        .commands {
            CommandGroup(
                replacing: .newItem
            ) {
                EmptyView()
            }
        }
    }
}
