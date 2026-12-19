import SwiftUI
import SwiftData

@main
@MainActor
struct FocusLockAIApp: App {
    @State private var store = StudyStore()

    var body: some Scene {
        Window(
            "FocusLock AI",
            id: "focuslock-main"
        ) {
            SetupView(store: store)
                .preferredColorScheme(.dark)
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
