import XCTest
import SwiftUI
import SwiftData
@testable import FocusLockAI

final class DeepFocusExitPolicyTests: XCTestCase {
    private func words(_ count: Int) -> String {
        (1...max(1, count))
            .map { "word\($0)" }
            .joined(separator: " ")
    }

    func testCooldownIsTwoToThreeMinutesAndClampsBounds() {
        XCTAssertGreaterThanOrEqual(
            DeepFocusExitPolicy.cooldownSeconds,
            120
        )
        XCTAssertLessThanOrEqual(
            DeepFocusExitPolicy.cooldownSeconds,
            180
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.cooldownSeconds,
            150
        )

        // A clock that moves backwards never shortens the wait.
        XCTAssertEqual(
            DeepFocusExitPolicy.cooldownRemaining(
                startedAtUptime: 100,
                nowUptime: 90
            ),
            DeepFocusExitPolicy.cooldownSeconds
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.cooldownRemaining(
                startedAtUptime: 100,
                nowUptime: 100
            ),
            150
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.cooldownRemaining(
                startedAtUptime: 100,
                nowUptime: 249.2
            ),
            1
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.cooldownRemaining(
                startedAtUptime: 100,
                nowUptime: 250
            ),
            0
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.cooldownRemaining(
                startedAtUptime: 100,
                nowUptime: 10_000
            ),
            0
        )
    }

    func testFormattedCountdown() {
        XCTAssertEqual(
            DeepFocusExitPolicy.formattedCountdown(seconds: 150),
            "2:30"
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.formattedCountdown(seconds: 61),
            "1:01"
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.formattedCountdown(seconds: 59),
            "0:59"
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.formattedCountdown(seconds: 0),
            "0:00"
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.formattedCountdown(seconds: -10),
            "0:00"
        )
    }

    func testReflectionWordCountIgnoresWhitespaceAndPunctuationOnlyTokens() {
        XCTAssertEqual(
            DeepFocusExitPolicy.reflectionWordCount(""),
            0
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.reflectionWordCount(
                " \n\t — … "
            ),
            0
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.reflectionWordCount(
                "one two three"
            ),
            3
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.reflectionWordCount(
                "well-known idea\nsecond line"
            ),
            4
        )
        XCTAssertEqual(
            DeepFocusExitPolicy.reflectionWordCount(
                words(
                    DeepFocusExitPolicy
                        .minimumReflectionWords
                )
            ),
            DeepFocusExitPolicy.minimumReflectionWords
        )
    }

    func testPassageAndPromptAreUsableCopies() {
        let passage = DeepFocusExitPolicy.passage

        XCTAssertGreaterThanOrEqual(passage.count, 250)
        XCTAssertFalse(passage.contains("\n"))
        XCTAssertFalse(passage.contains("\r"))
        XCTAssertTrue(
            passage.unicodeScalars.allSatisfy {
                $0.isASCII
                    && $0.value >= 0x20
                    && $0.value != 0x7F
            }
        )
        XCTAssertTrue(
            passage.hasPrefix("Attention")
        )
        XCTAssertTrue(passage.hasSuffix("speed."))
        XCTAssertFalse(
            DeepFocusExitPolicy.reflectionPrompt.isEmpty
        )
        XCTAssertGreaterThanOrEqual(
            DeepFocusExitPolicy.maximumReflectionCharacters,
            1_000
        )
    }

    func testCanExitRequiresCooldownReflectionAndExactPassage() {
        let start: TimeInterval = 500
        let afterCooldown =
            start
            + Double(DeepFocusExitPolicy.cooldownSeconds)
        let reflection = words(
            DeepFocusExitPolicy.minimumReflectionWords
        )
        let passage = DeepFocusExitPolicy.passage

        XCTAssertTrue(
            DeepFocusExitPolicy.canExit(
                reflection: reflection,
                typedPassage: passage,
                startedAtUptime: start,
                nowUptime: afterCooldown
            )
        )
        XCTAssertTrue(
            DeepFocusExitPolicy.canExit(
                reflection: reflection,
                typedPassage: passage,
                startedAtUptime: start,
                nowUptime: afterCooldown + 500
            )
        )

        // Cool-down still running.
        XCTAssertFalse(
            DeepFocusExitPolicy.canExit(
                reflection: reflection,
                typedPassage: passage,
                startedAtUptime: start,
                nowUptime: afterCooldown - 0.5
            )
        )

        // Reflection below the word minimum.
        XCTAssertFalse(
            DeepFocusExitPolicy.canExit(
                reflection: words(
                    DeepFocusExitPolicy
                        .minimumReflectionWords - 1
                ),
                typedPassage: passage,
                startedAtUptime: start,
                nowUptime: afterCooldown
            )
        )
        XCTAssertFalse(
            DeepFocusExitPolicy.canExit(
                reflection: "   \n  ",
                typedPassage: passage,
                startedAtUptime: start,
                nowUptime: afterCooldown
            )
        )

        let passageVariants = [
            passage.lowercased(),
            passage + " ",
            " " + passage,
            String(passage.dropLast()),
            String(passage.dropFirst()),
            ""
        ]

        for variant in passageVariants {
            XCTAssertFalse(
                DeepFocusExitPolicy.canExit(
                    reflection: reflection,
                    typedPassage: variant,
                    startedAtUptime: start,
                    nowUptime: afterCooldown
                ),
                "Expected passage mismatch to block exit"
            )
        }
    }
}

private final class DeepFocusPresentationProbe {
    var started = false
    var presentedDeepFocus = false
}

@MainActor
final class DeepFocusSessionTests: XCTestCase {
    func testDeepFocusToggleIsVisibleToPresenterAndResetsAfterFinish() async throws {
        let container = try makeTestContainer()
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let probe = DeepFocusPresentationProbe()

        let store = StudyStore(
            aiService: FakeAIService(),
            preferences: makeTestPreferences(),
            library: LibraryStore.inMemory(),
            credentialExists: { _ in true },
            presentWorkspace: { store, _ in
                probe.started = true
                probe.presentedDeepFocus =
                    store.deepFocusEnabled
            }
        )

        try addTestDocuments(
            [
                ImportedDocument(
                    title: "Biology",
                    text: "Cells divide."
                )
            ],
            to: store
        )

        store.durationMinutes = 25
        XCTAssertFalse(store.deepFocusEnabled)

        store.deepFocusEnabled = true

        let started = await store.begin(
            context: context
        )

        XCTAssertTrue(started)
        XCTAssertTrue(probe.started)
        XCTAssertTrue(probe.presentedDeepFocus)
        XCTAssertTrue(store.deepFocusEnabled)
        XCTAssertNotNil(store.session)

        store.finishSession(
            completed: false,
            focused: 5,
            context: context
        )

        XCTAssertFalse(store.deepFocusEnabled)
        XCTAssertNil(store.session)

        // The next session defaults back to a normal focus session.
        probe.started = false
        probe.presentedDeepFocus = true

        let restarted = await store.begin(
            context: context
        )

        XCTAssertTrue(restarted)
        XCTAssertTrue(probe.started)
        XCTAssertFalse(probe.presentedDeepFocus)
        XCTAssertFalse(store.deepFocusEnabled)
        XCTAssertNotNil(store.session)
        XCTAssertEqual(store.lock.isDeepFocus, false)

        store.finishSession(
            completed: true,
            focused: 25,
            context: context
        )
    }

    func testDeepFocusToggleStaysOffByDefaultForPlainSessions() async throws {
        let container = try makeTestContainer()
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let probe = DeepFocusPresentationProbe()

        let store = StudyStore(
            aiService: FakeAIService(),
            preferences: makeTestPreferences(),
            library: LibraryStore.inMemory(),
            credentialExists: { _ in true },
            presentWorkspace: { store, _ in
                probe.started = true
                probe.presentedDeepFocus =
                    store.deepFocusEnabled
            }
        )

        try addTestDocuments(
            [
                ImportedDocument(
                    title: "Chemistry",
                    text: "Atoms bond."
                )
            ],
            to: store
        )

        store.durationMinutes = 25

        let started = await store.begin(
            context: context
        )

        XCTAssertTrue(started)
        XCTAssertTrue(probe.started)
        XCTAssertFalse(probe.presentedDeepFocus)
        XCTAssertFalse(store.deepFocusEnabled)

        store.finishSession(
            completed: true,
            focused: 25,
            context: context
        )

        XCTAssertFalse(store.deepFocusEnabled)
    }
}

@MainActor
final class DeepFocusEntryFieldTests: XCTestCase {
    private func makeCoordinator(
        _ kind: DeepFocusEntryKind
    ) -> DeepFocusEntryField.Coordinator {
        DeepFocusEntryField(
            kind: kind,
            text: .constant("")
        )
        .makeCoordinator()
    }

    func testPassageDelegateRejectsBulkInsertionAndNewlines() {
        let coordinator = makeCoordinator(.passage)
        let textView = NSTextView()
        textView.string = ""
        let start = NSRange(location: 0, length: 0)

        // Multi-character replacements (the path a paste would take) fail.
        XCTAssertFalse(
            coordinator.textView(
                textView,
                shouldChangeTextIn: start,
                replacementString: "Attention"
            )
        )
        XCTAssertFalse(
            coordinator.textView(
                textView,
                shouldChangeTextIn: start,
                replacementString: "  "
            )
        )
        XCTAssertFalse(
            coordinator.textView(
                textView,
                shouldChangeTextIn: start,
                replacementString: "\n"
            )
        )
        XCTAssertFalse(
            coordinator.textView(
                textView,
                shouldChangeTextIn: start,
                replacementString: "\r"
            )
        )
        XCTAssertFalse(
            coordinator.textView(
                textView,
                shouldChangeTextIn: start,
                replacementString: "\t"
            )
        )

        // Single printable characters and deletions are allowed.
        XCTAssertTrue(
            coordinator.textView(
                textView,
                shouldChangeTextIn: start,
                replacementString: "A"
            )
        )
        XCTAssertTrue(
            coordinator.textView(
                textView,
                shouldChangeTextIn: start,
                replacementString: ";"
            )
        )
        XCTAssertTrue(
            coordinator.textView(
                textView,
                shouldChangeTextIn: NSRange(
                    location: 0,
                    length: 1
                ),
                replacementString: ""
            )
        )
        XCTAssertTrue(
            coordinator.textView(
                textView,
                shouldChangeTextIn: NSRange(
                    location: 0,
                    length: 1
                ),
                replacementString: nil
            )
        )

        textView.string = DeepFocusExitPolicy.passage

        XCTAssertFalse(
            coordinator.textView(
                textView,
                shouldChangeTextIn: NSRange(
                    location: textView.string.count,
                    length: 0
                ),
                replacementString: "a"
            )
        )
        XCTAssertTrue(
            coordinator.textView(
                textView,
                shouldChangeTextIn: NSRange(
                    location: 0,
                    length: 1
                ),
                replacementString: "B"
            )
        )
    }

    func testReflectionDelegateRejectsPasteAndEnforcesCharacterCap() {
        let coordinator = makeCoordinator(.reflection)
        let textView = NSTextView()
        textView.string = ""
        let start = NSRange(location: 0, length: 0)

        XCTAssertFalse(
            coordinator.textView(
                textView,
                shouldChangeTextIn: start,
                replacementString: "pasted reflection text"
            )
        )
        XCTAssertTrue(
            coordinator.textView(
                textView,
                shouldChangeTextIn: start,
                replacementString: "\n"
            )
        )
        XCTAssertTrue(
            coordinator.textView(
                textView,
                shouldChangeTextIn: start,
                replacementString: "a"
            )
        )

        textView.string = String(
            repeating: "x",
            count: DeepFocusExitPolicy
                .maximumReflectionCharacters
        )

        XCTAssertFalse(
            coordinator.textView(
                textView,
                shouldChangeTextIn: NSRange(
                    location: textView.string.count,
                    length: 0
                ),
                replacementString: "a"
            )
        )
    }

    func testManualOnlyTextViewRefusesPasteboardReads() {
        let view = ManualOnlyTextView()
        let pasteboard = NSPasteboard.withUniqueName()

        pasteboard.clearContents()
        pasteboard.setString("pasted", forType: .string)

        XCTAssertFalse(
            view.readSelection(
                from: pasteboard,
                type: .string
            )
        )

        pasteboard.releaseGlobally()
    }
}

@MainActor
final class DeepFocusLockManagerTests: XCTestCase {
    func testLockManagerDefaultsToNormalModeAndIgnoresInactiveExit() {
        let lock = WindowLockManager()

        XCTAssertFalse(lock.isDeepFocus)
        XCTAssertFalse(lock.isActive)

        lock.requestExit()
        XCTAssertFalse(lock.showEmergencyExit)
        XCTAssertFalse(lock.isDeepFocus)

        lock.finish(completed: false)
        XCTAssertFalse(lock.isDeepFocus)
        XCTAssertFalse(lock.isActive)
    }

    func testInvalidDeepFocusStartDoesNotActivateLock() {
        let lock = WindowLockManager()

        XCTAssertThrowsError(
            try lock.start(
                duration: 0,
                deepFocus: true,
                content: { EmptyView() },
                onFinish: { _, _ in }
            )
        ) { error in
            XCTAssertEqual(
                error as? WindowLockError,
                .invalidDuration
            )
        }

        XCTAssertFalse(lock.isActive)
        XCTAssertFalse(lock.isDeepFocus)
        XCTAssertFalse(lock.showEmergencyExit)
    }
}
