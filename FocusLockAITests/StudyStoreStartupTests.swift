import XCTest
import SwiftUI
import SwiftData
@testable import FocusLockAI

private struct SimulatedKeychainError: LocalizedError, Sendable {
    var errorDescription: String? {
        "Simulated Keychain failure"
    }
}

@MainActor
final class StudyStoreStartupTests: XCTestCase {
    func testBeginRejectsMissingMaterials() async throws {
        let harness = try makeStoreHarness()

        let started = await harness.store.begin(context: harness.context)

        XCTAssertFalse(started)
        XCTAssertEqual(harness.store.errorMessage, "Add study materials first.")
        XCTAssertNil(harness.store.session)
        XCTAssertFalse(harness.store.isStarting)
        XCTAssertEqual(harness.probe.count, 0)
        XCTAssertTrue(try fetchAll(StudySession.self, in: harness.context).isEmpty)
    }

    func testBeginAllowsMaterialsOverPreviousCharacterLimit() async throws {
        let harness = try makeStoreHarness()
        harness.store.pastedNotes = String(
            repeating: "a",
            count: 120_000
        )

        XCTAssertTrue(harness.store.hasNotes)
        XCTAssertNil(harness.store.previewSnapshot.validationError)

        let started = await harness.store.begin(context: harness.context)

        XCTAssertTrue(started)
        XCTAssertEqual(harness.store.referenceCharacterCount, 120_000)
        XCTAssertNotNil(harness.store.session)
        XCTAssertNil(harness.store.errorMessage)
    }

    func testBeginRejectsInvalidDurationModelAndCredentials() async throws {
        let harness = try makeStoreHarness()
        try addTestDocuments(
            [ImportedDocument(title: "Notes", text: "Cells divide.")],
            to: harness.store
        )

        // Invalid duration.
        harness.store.durationMinutes = 0

        await assertBegin(false, store: harness.store, context: harness.context)
        XCTAssertEqual(
            harness.store.errorMessage,
            WindowLockError.invalidDuration.errorDescription
        )
        XCTAssertNil(harness.store.session)
        XCTAssertEqual(harness.probe.count, 0)

        harness.store.durationMinutes = 25

        // Invalid model identifier.
        harness.store.setModel("gpt 4o with spaces")

        XCTAssertNotNil(harness.store.modelValidationError)
        await assertBegin(false, store: harness.store, context: harness.context)
        XCTAssertEqual(
            harness.store.errorMessage,
            harness.store.modelValidationError
        )
        XCTAssertNil(harness.store.session)
        XCTAssertEqual(harness.probe.count, 0)

        // Gemini rejects a models/ prefix before any network request.
        harness.store.selectProvider(.gemini)
        harness.store.setModel("models/gemini-2.5-flash")

        XCTAssertTrue(
            harness.store.modelValidationError?.contains("bare Gemini model ID") == true
        )
        await assertBegin(false, store: harness.store, context: harness.context)
        XCTAssertNil(harness.store.session)

        // Missing credential for a cloud provider.
        let missing = try makeStoreHarness(
            credentials: { _ in false }
        )
        try addTestDocuments(
            [ImportedDocument(title: "Notes", text: "Cells divide.")],
            to: missing.store
        )

        await assertBegin(false, store: missing.store, context: missing.context)
        XCTAssertEqual(
            missing.store.errorMessage,
            "Add your OpenAI API key in Settings before starting."
        )
        XCTAssertNil(missing.store.session)
        XCTAssertEqual(missing.probe.count, 0)
        XCTAssertTrue(try fetchAll(StudySession.self, in: missing.context).isEmpty)

        // Keychain failures are surfaced without starting a session.
        let failing = try makeStoreHarness(
            credentials: { _ in throw SimulatedKeychainError() }
        )
        try addTestDocuments(
            [ImportedDocument(title: "Notes", text: "Cells divide.")],
            to: failing.store
        )

        await assertBegin(false, store: failing.store, context: failing.context)
        XCTAssertEqual(
            failing.store.errorMessage,
            "Could not check the OpenAI API key in Keychain: Simulated Keychain failure"
        )
        XCTAssertNil(failing.store.session)
        XCTAssertEqual(failing.probe.count, 0)
        XCTAssertTrue(try fetchAll(StudySession.self, in: failing.context).isEmpty)
    }

    func testOllamaStartCreatesPersistedSessionWithoutCredentialCheck() async throws {
        let harness = try makeStoreHarness(
            credentials: { _ in
                throw SimulatedKeychainError()
            }
        )
        harness.store.selectProvider(.ollama)
        try addTestDocuments(
            [
                ImportedDocument(title: "Biology", text: "Cells divide."),
                ImportedDocument(title: "Chemistry", text: "Atoms bond.")
            ],
            to: harness.store
        )
        harness.store.pastedNotes = "Pasted note"
        harness.store.durationMinutes = 25

        let started = await harness.store.begin(context: harness.context)

        XCTAssertTrue(started)
        XCTAssertEqual(harness.probe.count, 1)
        XCTAssertFalse(harness.store.isStarting)
        XCTAssertNil(harness.store.errorMessage)

        let session = try XCTUnwrap(harness.store.session)
        let sessionID = session.id

        XCTAssertEqual(session.plannedSeconds, 1_500)
        XCTAssertEqual(session.provider, AIProvider.ollama.rawValue)
        XCTAssertEqual(session.model, "llava")
        XCTAssertFalse(session.completed)
        XCTAssertEqual(session.focusedSeconds, 0)
        XCTAssertEqual(session.totalAnswers, 0)
        XCTAssertEqual(session.accuracy, 0)
        XCTAssertEqual(session.scratchpad, "")
        XCTAssertNil(session.endedAt)
        XCTAssertEqual(
            session.notes.map(\.title).sorted(),
            ["Personal Notes", "Study Library"]
        )
        XCTAssertEqual(
            session.notes.first(where: { $0.title == "Personal Notes" })?.content,
            "Pasted note"
        )
        let libraryNote = try XCTUnwrap(
            session.notes.first(where: { $0.title == "Study Library" })
        )
        XCTAssertTrue(libraryNote.content.contains("- Biology"))
        XCTAssertTrue(libraryNote.content.contains("- Chemistry"))
        XCTAssertFalse(libraryNote.content.contains("Cells divide."))

        XCTAssertEqual(harness.store.usageLabel, "~0 tokens · Ollama (localhost)")
        XCTAssertEqual(harness.store.activeModel, "llava")

        // Reference material is fixed when the session starts.
        let originalReference = harness.store.referenceText

        harness.store.pastedNotes = "Changed after start"

        XCTAssertEqual(harness.store.referenceText, originalReference)
        XCTAssertFalse(harness.store.referenceText.contains("Changed after start"))

        // A second begin is rejected while a session exists.
        await assertBegin(false, store: harness.store, context: harness.context)
        XCTAssertEqual(harness.probe.count, 1)
        XCTAssertEqual(
            try fetchAll(StudySession.self, in: harness.context).count,
            1
        )

        // Finish with an over-large focus value; it must be bounded.
        harness.store.finishSession(
            completed: true,
            focused: 999_999,
            context: harness.context
        )

        XCTAssertNil(harness.store.session)
        XCTAssertTrue(harness.store.summarySaved)
        XCTAssertNil(harness.store.summarySaveError)
        XCTAssertEqual(harness.store.scratchpad, "")

        let summary = try XCTUnwrap(harness.store.summary)

        XCTAssertEqual(summary.id, sessionID)
        XCTAssertTrue(summary.completed)
        XCTAssertEqual(summary.focusedSeconds, 1_500)
        XCTAssertNotNil(summary.endedAt)

        // Reload from a fresh context to verify persistence.
        let verificationContext = ModelContext(harness.container)
        let persisted = try fetchAll(
            StudySession.self,
            in: verificationContext
        )

        XCTAssertEqual(persisted.count, 1)
        XCTAssertEqual(persisted.first?.id, sessionID)
        XCTAssertEqual(persisted.first?.completed, true)
        XCTAssertEqual(persisted.first?.focusedSeconds, 1_500)
        XCTAssertEqual(persisted.first?.provider, "Ollama")
        XCTAssertEqual(persisted.first?.model, "llava")
        XCTAssertEqual(persisted.first?.notes.count, 2)
        XCTAssertFalse(
            persisted.first?.notes.contains(where: {
                $0.content.contains("Changed after start")
            }) ?? true
        )

        harness.store.dismissSummary()

        XCTAssertNil(harness.store.summary)
        XCTAssertFalse(harness.store.summarySaved)
        XCTAssertNil(harness.store.summarySaveError)
    }

    func testBeginRollsBackPersistedSessionWhenWorkspacePresentationFails() async throws {
        let probe = PresentationProbe()
        probe.error = WindowLockError.noUsableDisplay

        let harness = try makeStoreHarness(probe: probe)
        try addTestDocuments(
            [ImportedDocument(title: "Notes", text: "Cells divide.")],
            to: harness.store
        )

        await assertBegin(false, store: harness.store, context: harness.context)

        XCTAssertEqual(probe.count, 1)
        XCTAssertNil(harness.store.session)
        XCTAssertFalse(harness.store.isStarting)
        XCTAssertEqual(
            harness.store.errorMessage,
            WindowLockError.noUsableDisplay.errorDescription
        )
        XCTAssertTrue(try fetchAll(StudySession.self, in: harness.context).isEmpty)
        XCTAssertTrue(try fetchAll(StudyNote.self, in: harness.context).isEmpty)

        let verificationContext = ModelContext(harness.container)
        XCTAssertTrue(
            try fetchAll(StudySession.self, in: verificationContext).isEmpty
        )

        // Post-rollback operations are harmless no-ops.
        harness.store.checkpointFocusedTime(30)
        harness.store.flushScratchpadCheckpoint()
        harness.store.finishSession(
            completed: true,
            focused: 30,
            context: harness.context
        )

        XCTAssertNil(harness.store.summary)
        XCTAssertTrue(harness.store.hasNotes)
    }

    func testCheckpointsAndScratchpadPersistDuringAndAtEndOfSession() async throws {
        let harness = try makeStoreHarness()
        try addTestDocuments(
            [ImportedDocument(title: "Notes", text: "Cells divide.")],
            to: harness.store
        )
        harness.store.durationMinutes = 10

        // Finishing without an active session is a no-op.
        harness.store.finishSession(
            completed: true,
            focused: 10,
            context: harness.context
        )
        XCTAssertNil(harness.store.summary)

        await assertBegin(true, store: harness.store, context: harness.context)
        let sessionID = try XCTUnwrap(harness.store.session?.id)

        harness.store.checkpointFocusedTime(120)
        XCTAssertEqual(harness.store.session?.focusedSeconds, 120)

        let afterCheckpoint = ModelContext(harness.container)
        XCTAssertEqual(
            try fetchAll(StudySession.self, in: afterCheckpoint).first?.focusedSeconds,
            120
        )

        // Bounds are enforced for large and negative checkpoints.
        harness.store.checkpointFocusedTime(99_999)
        XCTAssertEqual(harness.store.session?.focusedSeconds, 600)

        harness.store.checkpointFocusedTime(-5)
        XCTAssertEqual(harness.store.session?.focusedSeconds, 0)

        harness.store.scratchpad = "First thought"
        harness.store.flushScratchpadCheckpoint()
        XCTAssertEqual(harness.store.session?.scratchpad, "First thought")
        XCTAssertFalse(harness.store.checkpointSaveFailed)

        let afterScratchpad = ModelContext(harness.container)
        XCTAssertEqual(
            try fetchAll(StudySession.self, in: afterScratchpad).first?.scratchpad,
            "First thought"
        )

        // Flushing twice is harmless.
        harness.store.flushScratchpadCheckpoint()
        XCTAssertEqual(harness.store.session?.scratchpad, "First thought")

        harness.store.scratchpad = "Final thought"
        harness.store.finishSession(
            completed: false,
            focused: 45,
            context: harness.context
        )

        XCTAssertNil(harness.store.session)
        XCTAssertEqual(harness.store.scratchpad, "")
        XCTAssertTrue(harness.store.summarySaved)
        XCTAssertEqual(harness.store.summary?.id, sessionID)
        XCTAssertEqual(harness.store.summary?.completed, false)
        XCTAssertEqual(harness.store.summary?.focusedSeconds, 45)
        XCTAssertEqual(harness.store.summary?.scratchpad, "Final thought")

        let finalContext = ModelContext(harness.container)
        let persisted = try XCTUnwrap(
            try fetchAll(StudySession.self, in: finalContext).first
        )

        XCTAssertEqual(persisted.id, sessionID)
        XCTAssertEqual(persisted.completed, false)
        XCTAssertEqual(persisted.focusedSeconds, 45)
        XCTAssertEqual(persisted.scratchpad, "Final thought")
        XCTAssertNotNil(persisted.endedAt)
    }

    func testRetrySummarySaveSucceedsAfterInitialSave() async throws {
        let harness = try makeStoreHarness()
        try addTestDocuments(
            [ImportedDocument(title: "Notes", text: "Cells divide.")],
            to: harness.store
        )
        await assertBegin(true, store: harness.store, context: harness.context)

        harness.store.finishSession(
            completed: true,
            focused: 60,
            context: harness.context
        )

        XCTAssertTrue(harness.store.summarySaved)
        XCTAssertNil(harness.store.summarySaveError)

        harness.store.retrySummarySave()

        XCTAssertTrue(harness.store.summarySaved)
        XCTAssertNil(harness.store.summarySaveError)

        let sessionID = try XCTUnwrap(harness.store.summary?.id)

        harness.store.dismissSummary()

        // Retrying after the summary context was cleared reports a clear error.
        harness.store.retrySummarySave()

        XCTAssertFalse(harness.store.summarySaved)
        XCTAssertEqual(
            harness.store.summarySaveError,
            "Session save data is unavailable."
        )
        XCTAssertNotNil(sessionID)

        harness.store.dismissSummary()
        XCTAssertNil(harness.store.summarySaveError)
    }

    func testDocumentImportsAppendSkipDuplicatesAndReportFailures() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "FocusLockStoreImport-\(UUID().uuidString)",
                isDirectory: true
            )
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let notesURL = directory.appendingPathComponent("notes.txt")
        try "Cells divide.".write(
            to: notesURL,
            atomically: true,
            encoding: .utf8
        )

        let emptyURL = directory.appendingPathComponent("empty.txt")
        try "".write(
            to: emptyURL,
            atomically: true,
            encoding: .utf8
        )

        let harness = try makeStoreHarness()

        XCTAssertEqual(harness.store.previewSnapshot.characterCount, 0)

        let task = harness.store.importDocuments([
            notesURL,
            notesURL,
            emptyURL
        ])

        await task.value

        XCTAssertFalse(harness.store.isImportingDocuments)
        XCTAssertNil(harness.store.importProgress)
        XCTAssertEqual(harness.store.library.documents.count, 1)
        XCTAssertEqual(harness.store.library.documents.first?.title, "notes.txt")
        XCTAssertEqual(harness.store.library.documents.first?.format, "TXT")
        XCTAssertTrue(harness.store.hasNotes)
        XCTAssertEqual(harness.store.referenceCharacterCount, 13)

        let feedback = try XCTUnwrap(harness.store.importFeedback)

        XCTAssertTrue(feedback.contains("Imported 1 file."))
        XCTAssertTrue(feedback.contains("Skipped duplicate: notes.txt."))
        XCTAssertTrue(feedback.contains("Could not import 1 file"))
        XCTAssertTrue(feedback.contains("empty.txt"))
        XCTAssertTrue(feedback.contains("The document could not be read."))

        // Importing the same content again is skipped.
        let secondTask = harness.store.importDocuments([notesURL])
        await secondTask.value

        XCTAssertEqual(harness.store.library.documents.count, 1)
        let secondFeedback = try XCTUnwrap(harness.store.importFeedback)
        XCTAssertTrue(secondFeedback.contains("Skipped duplicate: notes.txt."))
        XCTAssertFalse(secondFeedback.contains("Imported"))

        // Cancelling when no import is active is harmless.
        harness.store.cancelDocumentImports()
        XCTAssertEqual(harness.store.importFeedback, secondFeedback)
        XCTAssertFalse(harness.store.isImportingDocuments)
    }

    func testStorePreferencesPersistPerProviderAndValidateModels() {
        let preferences = makeTestPreferences()
        let store = makeTestStore(preferences: preferences)

        XCTAssertEqual(store.provider, .openAI)
        XCTAssertEqual(store.model, AIProvider.openAI.defaultModel)
        XCTAssertEqual(store.durationMinutes, 50)

        store.setModel("  gpt-4o-mini  ")
        XCTAssertEqual(store.model, "  gpt-4o-mini  ")
        XCTAssertNil(store.modelValidationError)

        store.normalizeModelForEditing()
        XCTAssertEqual(store.model, "gpt-4o-mini")
        XCTAssertEqual(preferences.loadModel(for: .openAI), "gpt-4o-mini")

        store.selectProvider(.anthropic)
        XCTAssertEqual(store.provider, .anthropic)
        XCTAssertEqual(store.model, AIProvider.anthropic.defaultModel)

        store.setModel("claude-3-5-sonnet-latest")
        store.selectProvider(.openAI)
        XCTAssertEqual(store.model, "gpt-4o-mini")

        store.selectProvider(.ollama)
        XCTAssertEqual(store.model, "llava")
        store.setModel("llama3.2:latest")
        store.normalizeModelForEditing()
        XCTAssertEqual(store.model, "llama3.2:latest")

        // Invalid input stays visible for correction but is not persisted.
        store.setModel("bad model name")
        XCTAssertNotNil(store.modelValidationError)
        store.normalizeModelForEditing()
        XCTAssertEqual(store.model, "bad model name")
        XCTAssertEqual(preferences.loadModel(for: .ollama), "llama3.2:latest")

        store.durationMinutes = 25
        store.durationMinutes = 0
        XCTAssertEqual(store.durationMinutes, 0)

        let reloaded = makeTestStore(preferences: preferences)

        XCTAssertEqual(reloaded.provider, .ollama)
        XCTAssertEqual(reloaded.model, "llama3.2:latest")
        XCTAssertEqual(reloaded.durationMinutes, 25)
        XCTAssertEqual(reloaded.usageLabel, "~0 tokens · Ollama (localhost)")

        // Gemini validation is provider-specific in the store too.
        reloaded.selectProvider(.gemini)
        reloaded.setModel("models/gemini-2.5-flash")
        XCTAssertTrue(
            reloaded.modelValidationError?.contains("bare Gemini model ID") == true
        )
    }

    func testCascadeDeleteRemovesRelatedModels() throws {
        let container = try makeTestContainer()
        let context = ModelContext(container)
        context.autosaveEnabled = false

        let session = StudySession(
            plannedSeconds: 600,
            provider: "Ollama",
            model: "llava"
        )
        let note = StudyNote(title: "Note", content: "Body")
        let card = Flashcard(
            front: "Front",
            back: "Back",
            concept: "Concept",
            answeredCorrectly: true
        )
        let submission = WorkSubmission(
            imageData: Data([1, 2, 3]),
            feedback: "Feedback"
        )

        session.notes.append(note)
        session.flashcards.append(card)
        session.submissions.append(submission)
        context.insert(session)
        try context.save()

        let verification = ModelContext(container)
        XCTAssertEqual(try fetchAll(StudySession.self, in: verification).count, 1)
        XCTAssertEqual(try fetchAll(StudyNote.self, in: verification).count, 1)
        XCTAssertEqual(try fetchAll(Flashcard.self, in: verification).count, 1)
        XCTAssertEqual(try fetchAll(WorkSubmission.self, in: verification).count, 1)

        let toDelete = try XCTUnwrap(
            try fetchAll(StudySession.self, in: verification).first
        )
        verification.delete(toDelete)
        try verification.save()

        let afterDelete = ModelContext(container)
        XCTAssertTrue(try fetchAll(StudySession.self, in: afterDelete).isEmpty)
        XCTAssertTrue(try fetchAll(StudyNote.self, in: afterDelete).isEmpty)
        XCTAssertTrue(try fetchAll(Flashcard.self, in: afterDelete).isEmpty)
        XCTAssertTrue(try fetchAll(WorkSubmission.self, in: afterDelete).isEmpty)
    }

    func testInterruptedSessionsAreRecoveredWithoutAutoResuming() async throws {
        let harness = try makeStoreHarness()

        let interrupted = StudySession(
            plannedSeconds: 600,
            provider: "Ollama",
            model: "llava"
        )
        interrupted.focusedSeconds = 90
        interrupted.scratchpad = "Saved scratchpad"
        interrupted.notes.append(
            StudyNote(title: "Notes", content: "Saved notes")
        )

        let finished = StudySession(
            plannedSeconds: 600,
            provider: "Ollama",
            model: "llava"
        )
        finished.completed = true
        finished.endedAt = Date()
        finished.focusedSeconds = 600

        harness.context.insert(interrupted)
        harness.context.insert(finished)
        try harness.context.save()

        XCTAssertNil(harness.store.session)
        XCTAssertFalse(harness.store.lock.isActive)
        XCTAssertEqual(harness.probe.count, 0)
        XCTAssertEqual(harness.store.usageLabel, "No token estimate yet")
        XCTAssertEqual(harness.store.referenceCharacterCount, 0)

        let sessions = try fetchAll(StudySession.self, in: harness.context)
        let recovered = StudyRecovery.interruptedSessions(from: sessions)

        XCTAssertEqual(recovered.map(\.id), [interrupted.id])
        XCTAssertEqual(recovered.first?.focusedSeconds, 90)
        XCTAssertEqual(recovered.first?.scratchpad, "Saved scratchpad")
        XCTAssertEqual(recovered.first?.notes.first?.content, "Saved notes")
        XCTAssertNil(recovered.first?.endedAt)

        // Starting a new session after an interruption works normally and does
        // not mutate or resume the interrupted record.
        try addTestDocuments(
            [ImportedDocument(title: "New", text: "Fresh material")],
            to: harness.store
        )

        await assertBegin(true, store: harness.store, context: harness.context)
        XCTAssertNotEqual(harness.store.session?.id, interrupted.id)
        XCTAssertEqual(interrupted.endedAt, nil)
        XCTAssertFalse(interrupted.completed)
        XCTAssertEqual(interrupted.focusedSeconds, 90)

        harness.store.finishSession(
            completed: true,
            focused: 10,
            context: harness.context
        )
    }

    func testWindowLockManagerRejectsInvalidDurationWithoutTouchingDisplays() {
        let lock = WindowLockManager()

        XCTAssertEqual(lock.formattedTime, "00:00")
        XCTAssertEqual(lock.progress, 0)
        XCTAssertEqual(lock.focusedSeconds, 0)
        XCTAssertFalse(lock.isActive)
        XCTAssertFalse(lock.isIdle)

        lock.requestExit()
        XCTAssertFalse(lock.showEmergencyExit)
        lock.finish(completed: true)
        XCTAssertFalse(lock.isActive)
        XCTAssertEqual(lock.focusedSeconds, 0)

        XCTAssertThrowsError(
            try lock.start(
                duration: 0,
                content: { EmptyView() },
                onFinish: { _, _ in }
            )
        ) { error in
            XCTAssertEqual(error as? WindowLockError, .invalidDuration)
        }

        XCTAssertThrowsError(
            try lock.start(
                duration: 14_401,
                content: { EmptyView() },
                onFinish: { _, _ in }
            )
        ) { error in
            XCTAssertEqual(error as? WindowLockError, .invalidDuration)
        }

        XCTAssertFalse(lock.isActive)
        XCTAssertFalse(lock.isIdle)
        XCTAssertEqual(lock.progress, 0)

        let errors: [WindowLockError] = [
            .alreadyActive,
            .invalidDuration,
            .noUsableDisplay,
            .noUsableWindow
        ]

        for error in errors {
            XCTAssertFalse((error.errorDescription ?? "").isEmpty)
        }
    }
}
