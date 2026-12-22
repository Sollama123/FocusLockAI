import SwiftUI
import SwiftData
import AppKit

/// Unit tests are hosted by the app. Under XCTest, run a bare application with
/// no window, no Dock icon and no production store.
@main
@MainActor
enum FocusLockMain {
    static func main() {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            NSApplication.shared.setActivationPolicy(.prohibited)
            NSApplication.shared.run()
        } else {
            FocusLockAIApp.main()
        }
    }
}

@MainActor
struct FocusLockAIApp: App {
    @State private var store = StudyStore()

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
