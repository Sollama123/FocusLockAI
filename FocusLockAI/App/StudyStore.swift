import SwiftUI
import SwiftData
import Observation
import AppKit

struct TutorModeState: Equatable {
    var draft = ""
    var completedResponse = ""
    var messages: [TutorMessage] = []
    var question: StudyQuestion?
    var selectedAnswer: Int?
    var currentFlashcardID: UUID?
    var reportedConfidence = 0
    var workImage: Data?
    var recoverablePrompt: String?
}

struct ImportProgress: Equatable {
    let completed: Int
    let total: Int
    let currentTitle: String?
}

@MainActor
@Observable
final class StudyStore {
    let lock = WindowLockManager()

    let library: LibraryStore

    @ObservationIgnored
    private let aiService: AIService

    @ObservationIgnored
    private let preferences: AppPreferences

    @ObservationIgnored
    private let credentialExists:
        @Sendable (String) async throws -> Bool

    @ObservationIgnored
    private let presentWorkspace:
        (StudyStore, ModelContext) throws -> Void

    var pastedNotes = ""

    var durationMinutes = 50 {
        didSet {
            if durationMinutes != oldValue {
                preferences.saveDuration(durationMinutes)
            }
        }
    }

    var provider: AIProvider = .openAI

    var model = AIProvider.openAI.defaultModel

    var mode: TutorMode = .grade

    var modeStates: [TutorMode: TutorModeState] = [:]

    var isThinking = false

    var streamingResponse = ""

    private(set) var activeRequestMode: TutorMode?

    var scratchpad = "" {
        didSet {
            if scratchpad != oldValue {
                scheduleScratchpadCheckpoint()
            }
        }
    }

    var showScratchpad = false

    var deepFocusEnabled = false

    var session: StudySession?

    var summary: StudySession?

    var summarySaved = false

    var summarySaveError: String?

    var errorMessage: String?

    var importFeedback: String?

    var isImportingDocuments = false

    var importProgress: ImportProgress?

    var isImportingImage = false

    private(set) var isStarting = false

    var checkpointSaveFailed = false

    var estimatedInputTokens = 0

    var estimatedOutputTokens = 0

    /// nil until checked. A missing key never blocks a focus session, only the tutor.
    private(set) var tutorKeyMissing: Bool?

    @ObservationIgnored
    private var streamBuffer = ""

    @ObservationIgnored
    private var streamFlushTask: Task<Void, Never>?

    @ObservationIgnored
    private var terminationObserver: NSObjectProtocol?

    @ObservationIgnored
    private var referenceSnapshot: StudyReferenceSnapshot?

    @ObservationIgnored
    private var sessionContext: ModelContext?

    @ObservationIgnored
    private var summaryContext: ModelContext?

    @ObservationIgnored
    private var currentTask: Task<Void, Never>?

    @ObservationIgnored
    private var requestID = UUID()

    @ObservationIgnored
    private var activeRequestPrompt: String?

    @ObservationIgnored
    private var imageRevision = UUID()

    @ObservationIgnored
    private var activeImageToken: UUID?

    @ObservationIgnored
    private var imageImportTask: Task<Void, Never>?

    @ObservationIgnored
    private var documentImportTask: Task<Void, Never>?

    @ObservationIgnored
    private var activeDocumentImportToken: UUID?

    @ObservationIgnored
    private var focusCheckpointTask: Task<Void, Never>?

    @ObservationIgnored
    private var scratchpadCheckpointTask: Task<Void, Never>?

    init(
        aiService: AIService = StreamingAIService.shared,
        preferences: AppPreferences = AppPreferences(),
        library: LibraryStore? = nil,
        credentialExists: @escaping @Sendable (String) async throws -> Bool = {
            try KeychainHelper.shared.contains(account: $0)
        },
        presentWorkspace: ((StudyStore, ModelContext) throws -> Void)? = nil
    ) {
        self.aiService = aiService
        self.preferences = preferences
        self.library = library ?? LibraryStore()
        self.credentialExists = credentialExists

        let loadedProvider = preferences.loadProvider()
        provider = loadedProvider
        model = preferences.loadModel(for: loadedProvider)
        durationMinutes = preferences.loadDuration()

        modeStates = Dictionary(
            uniqueKeysWithValues: TutorMode.allCases.map {
                ($0, TutorModeState())
            }
        )

        self.presentWorkspace = presentWorkspace ?? { store, context in
            try store.lock.start(
                duration: store.session?.plannedSeconds ?? 0,
                deepFocus: store.deepFocusEnabled,
                content: {
                    LockedWorkspaceView(store: store)
                        .modelContext(context)
                },
                onWorkspaceShortcut: { shortcut in
                    store.handleWorkspaceShortcut(shortcut)
                },
                onFinish: { [weak store] completed, focused in
                    guard let store else {
                        return
                    }

                    store.finishSession(
                        completed: completed,
                        focused: focused,
                        context: context
                    )
                }
            )
        }

        // Quit, logout and shutdown: keep the latest focused time and scratchpad.
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.saveBeforeTermination()
            }
        }
    }

    deinit {
        if let terminationObserver {
            NotificationCenter.default.removeObserver(terminationObserver)
        }
    }

    func saveBeforeTermination() {
        guard let session else {
            return
        }

        session.focusedSeconds = max(
            session.focusedSeconds,
            min(session.plannedSeconds, lock.focusedSeconds)
        )
        session.scratchpad = scratchpad
        saveSessionCheckpoint()
    }

    func refreshTutorKey() async {
        let checked = provider

        guard checked.requiresAPIKey else {
            tutorKeyMissing = false
            return
        }

        let exists = try? await credentialExists(checked.keychainAccount)

        if checked == provider {
            tutorKeyMissing = exists.map { !$0 }
        }
    }

    /// Ends an interrupted session record so it stops being flagged. Keeps all data.
    func closeInterrupted(
        _ interrupted: StudySession,
        context: ModelContext
    ) {
        guard interrupted.endedAt == nil, interrupted.id != session?.id else {
            return
        }

        interrupted.endedAt = interrupted.startedAt
            .addingTimeInterval(Double(interrupted.focusedSeconds))

        do {
            try context.save()
        } catch {
            interrupted.endedAt = nil
            errorMessage = "Could not save: \(error.localizedDescription)"
        }
    }

    // MARK: - Setup-facing state

    var previewSnapshot: StudyReferenceSnapshot {
        StudyReferenceSnapshot(
            documents: library.documents.map {
                StudyReferenceDocument(
                    libraryDocument: $0
                )
            },
            pastedNotes: pastedNotes
        )
    }

    var referenceText: String {
        (referenceSnapshot ?? previewSnapshot).text
    }

    // These two are read on every Setup redraw, so they avoid building a
    // snapshot (which re-chunks all pasted notes).
    var referenceCharacterCount: Int {
        referenceSnapshot?.characterCount
            ?? library.documents.reduce(0) { $0 + $1.characterCount }
            + pastedNotes.trimmingCharacters(in: .whitespacesAndNewlines).count
    }

    var hasNotes: Bool {
        referenceSnapshot?.hasContent
            ?? (!library.documents.isEmpty
                || pastedNotes.contains { !$0.isWhitespace })
    }

    func removeLibraryDocument(
        _ id: Int64
    ) {
        do {
            try library.remove(id: id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    var modelValidationError: String? {
        provider.modelIdentifierError(model)
    }

    var activeModel: String {
        session?.model ?? AIProvider.normalizedModelIdentifier(model)
    }

    var usageLabel: String {
        let activeProvider = session
            .flatMap { AIProvider(rawValue: $0.provider) }
            ?? provider

        return UsageEstimator.label(
            inputTokens: estimatedInputTokens,
            outputTokens: estimatedOutputTokens,
            provider: activeProvider
        )
    }

    // MARK: - Tutor-facing state

    var prompt: String {
        get {
            state(mode).draft
        }
        set {
            updateState(mode) {
                $0.draft = newValue
            }
        }
    }

    var response: String {
        state(mode).completedResponse
    }

    var messages: [TutorMessage] {
        state(mode).messages
    }

    var question: StudyQuestion? {
        state(.quiz).question
    }

    var selectedAnswer: Int? {
        state(.quiz).selectedAnswer
    }

    var workImage: Data? {
        state(.grade).workImage
    }

    var recoverablePrompt: String? {
        state(mode).recoverablePrompt
    }

    var currentConfidence: Int {
        let quizState = state(.quiz)

        guard
            let cardID = quizState.currentFlashcardID,
            let card = session?.flashcards.first(where: { $0.id == cardID })
        else {
            return quizState.reportedConfidence
        }

        return card.confidence
    }

    // MARK: - Preferences

    func selectProvider(
        _ newProvider: AIProvider
    ) {
        guard newProvider != provider else {
            return
        }

        preferences.saveModel(model, for: provider)
        preferences.saveProvider(newProvider)

        provider = newProvider
        model = preferences.loadModel(for: newProvider)
    }

    func setModel(
        _ raw: String
    ) {
        model = raw
        preferences.saveModel(raw, for: provider)
    }

    func normalizeModelForEditing() {
        guard modelValidationError == nil else {
            return
        }

        model = AIProvider.normalizedModelIdentifier(model)
    }

    // MARK: - Document imports

    @discardableResult
    func importDocuments(
        _ urls: [URL]
    ) -> Task<Void, Never> {
        documentImportTask?.cancel()

        let token = UUID()
        activeDocumentImportToken = token

        isImportingDocuments = true
        importProgress = ImportProgress(
            completed: 0,
            total: urls.count,
            currentTitle: nil
        )
        importFeedback = nil

        let task = Task { @MainActor [weak self] in
            guard let self else {
                return
            }

            await self.runDocumentImports(urls, token: token)
        }

        documentImportTask = task
        return task
    }

    func cancelDocumentImports() {
        guard isImportingDocuments else {
            return
        }

        activeDocumentImportToken = nil
        documentImportTask?.cancel()
        documentImportTask = nil
        isImportingDocuments = false
        importProgress = nil
        importFeedback = "Import cancelled."
    }

    private func runDocumentImports(
        _ urls: [URL],
        token: UUID
    ) async {
        let accessedRoots = urls.filter {
            $0.startAccessingSecurityScopedResource()
        }

        defer {
            for url in accessedRoots {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let expandedURLs = await Task.detached(
            priority: .userInitiated
        ) {
            DocumentImporter.expand(urls: urls)
        }.value

        guard !expandedURLs.isEmpty else {
            if token == activeDocumentImportToken {
                activeDocumentImportToken = nil
                documentImportTask = nil
                isImportingDocuments = false
                importProgress = nil
                importFeedback = "No supported study files were found."
            }

            return
        }

        var failures: [String] = []
        var duplicates: [String] = []
        var imported = 0

        for (index, url) in expandedURLs.enumerated() {
            guard
                token == activeDocumentImportToken,
                !Task.isCancelled
            else {
                return
            }

            importProgress = ImportProgress(
                completed: index,
                total: expandedURLs.count,
                currentTitle: url.lastPathComponent
            )

            do {
                let file = try await DocumentImporter.importDocument(
                    from: url
                )

                guard
                    token == activeDocumentImportToken,
                    !Task.isCancelled
                else {
                    return
                }

                let outcome = try library.add(
                    document: file,
                    sourcePath: url.path
                )

                switch outcome {
                case .inserted:
                    imported += 1

                case .duplicate:
                    duplicates.append(file.title)
                }
            } catch is CancellationError {
                if token == activeDocumentImportToken {
                    activeDocumentImportToken = nil
                    documentImportTask = nil
                    isImportingDocuments = false
                    importProgress = nil
                    importFeedback = "Import cancelled."
                }

                return
            } catch {
                failures.append(
                    "\(url.lastPathComponent): \(error.localizedDescription)"
                )
            }

            guard token == activeDocumentImportToken else {
                return
            }

            importProgress = ImportProgress(
                completed: index + 1,
                total: expandedURLs.count,
                currentTitle: url.lastPathComponent
            )
        }

        guard token == activeDocumentImportToken else {
            return
        }

        activeDocumentImportToken = nil
        documentImportTask = nil
        isImportingDocuments = false
        importProgress = nil

        var parts: [String] = []

        if imported > 0 {
            parts.append(
                "Imported \(imported) file\(imported == 1 ? "" : "s")."
            )
        }

        if !duplicates.isEmpty {
            parts.append(
                "Skipped duplicate\(duplicates.count == 1 ? "" : "s"): \(duplicates.joined(separator: ", "))."
            )
        }

        if !failures.isEmpty {
            parts.append(
                "Could not import \(failures.count) file\(failures.count == 1 ? "" : "s"): \(failures.joined(separator: " "))"
            )
        }

        importFeedback = parts.isEmpty
            ? nil
            : parts.joined(separator: " ")
    }

    // MARK: - Session startup

    @discardableResult
    func begin(
        context: ModelContext
    ) async -> Bool {
        if isStarting {
            errorMessage = "A focus session is already starting."
            return false
        }

        guard !lock.isActive, session == nil else {
            return false
        }

        isStarting = true

        defer {
            isStarting = false
        }

        errorMessage = nil

        guard (1...240).contains(durationMinutes) else {
            errorMessage = WindowLockError.invalidDuration.errorDescription
            return false
        }

        guard !isImportingDocuments else {
            errorMessage = "Wait for document imports to finish or cancel them before starting."
            return false
        }

        let snapshot = previewSnapshot

        if let message = modelValidationError {
            errorMessage = message
            return false
        }

        let selectedProvider = provider
        let cleanedModel = AIProvider.normalizedModelIdentifier(model)
        let plannedSeconds = durationMinutes * 60

        let newSession = StudySession(
            plannedSeconds: plannedSeconds,
            provider: selectedProvider.rawValue,
            model: cleanedModel
        )

        for section in snapshot.sessionNotes {
            newSession.notes.append(
                StudyNote(
                    title: section.title,
                    content: section.content
                )
            )
        }

        context.insert(newSession)

        do {
            try context.save()
        } catch {
            context.delete(newSession)
            try? context.save()
            errorMessage =
                "Could not save the session before starting: \(error.localizedDescription)"
            return false
        }

        resetSessionScopedState()

        session = newSession
        sessionContext = context
        referenceSnapshot = snapshot

        summary = nil
        summarySaved = false
        summarySaveError = nil
        summaryContext = nil

        do {
            try presentWorkspace(self, context)
        } catch {
            context.delete(newSession)
            try? context.save()

            session = nil
            sessionContext = nil
            referenceSnapshot = nil

            cancelSessionTasks()

            errorMessage = (error as? LocalizedError)?
                .errorDescription
                ?? error.localizedDescription

            return false
        }

        startCheckpointTask()
        errorMessage = nil
        return true
    }

    // MARK: - Session finish and save recovery

    func finishSession(
        completed: Bool,
        focused: Int,
        context: ModelContext
    ) {
        guard let current = session else {
            return
        }

        let resolvedContext = sessionContext ?? context
        let boundedFocused = min(
            current.plannedSeconds,
            max(0, focused)
        )

        cancelRequest()
        cancelSessionTasks()
        errorMessage = nil

        current.completed = completed
        current.focusedSeconds = boundedFocused
        current.endedAt = Date()
        current.scratchpad = scratchpad

        session = nil
        sessionContext = nil
        referenceSnapshot = nil
        showScratchpad = false
        deepFocusEnabled = false
        checkpointSaveFailed = false

        summarySaved = false
        summarySaveError = nil

        do {
            try resolvedContext.save()
            summarySaved = true
        } catch {
            summarySaveError = error.localizedDescription
            checkpointSaveFailed = true
        }

        summary = current
        summaryContext = resolvedContext

        scratchpad = ""
    }

    func retrySummarySave() {
        guard
            summary != nil,
            let context = summaryContext
        else {
            summarySaveError = "Session save data is unavailable."
            summarySaved = false
            return
        }

        do {
            try context.save()
            summarySaved = true
            summarySaveError = nil
        } catch {
            summarySaved = false
            summarySaveError = error.localizedDescription
        }

    }

    func dismissSummary() {
        summary = nil
        summaryContext = nil
        summarySaved = false
        summarySaveError = nil
    }

    // MARK: - Incremental persistence

    private func startCheckpointTask() {
        focusCheckpointTask?.cancel()

        let task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(
                        nanoseconds: 20_000_000_000
                    )
                } catch {
                    return
                }

                guard let self, !Task.isCancelled else {
                    return
                }

                guard self.session != nil else {
                    return
                }

                self.checkpointFocusedTime(
                    self.lock.focusedSeconds
                )
            }
        }

        focusCheckpointTask = task
    }

    func checkpointFocusedTime(
        _ focusedSeconds: Int
    ) {
        guard let session else {
            return
        }

        let bounded = min(
            session.plannedSeconds,
            max(0, focusedSeconds)
        )

        guard bounded != session.focusedSeconds else {
            return
        }

        session.focusedSeconds = bounded
        saveSessionCheckpoint()
    }

    private func scheduleScratchpadCheckpoint() {
        scratchpadCheckpointTask?.cancel()

        guard
            session != nil,
            sessionContext != nil
        else {
            return
        }

        let task = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(
                    nanoseconds: 1_200_000_000
                )
            } catch {
                return
            }

            guard let self, !Task.isCancelled else {
                return
            }

            self.flushScratchpadCheckpoint()
        }

        scratchpadCheckpointTask = task
    }

    func flushScratchpadCheckpoint() {
        guard
            let session,
            sessionContext != nil,
            session.scratchpad != scratchpad
        else {
            return
        }

        session.scratchpad = scratchpad
        saveSessionCheckpoint()
    }

    private func saveSessionCheckpoint() {
        guard let context = sessionContext else {
            return
        }

        do {
            try context.save()
            checkpointSaveFailed = false
        } catch {
            checkpointSaveFailed = true
        }
    }

    private func cancelSessionTasks() {
        focusCheckpointTask?.cancel()
        focusCheckpointTask = nil

        scratchpadCheckpointTask?.cancel()
        scratchpadCheckpointTask = nil

        cancelImageImport()
    }

    private func resetSessionScopedState() {
        requestID = UUID()
        currentTask?.cancel()
        currentTask = nil
        activeRequestMode = nil
        activeRequestPrompt = nil
        isThinking = false
        resetStream()
        errorMessage = nil

        mode = .grade
        modeStates = Dictionary(
            uniqueKeysWithValues: TutorMode.allCases.map {
                ($0, TutorModeState())
            }
        )

        showScratchpad = false
        scratchpad = ""
        estimatedInputTokens = 0
        estimatedOutputTokens = 0
        checkpointSaveFailed = false
        imageRevision = UUID()
        cancelImageImport()
    }

    // MARK: - Tutor mode state

    private func state(
        _ mode: TutorMode
    ) -> TutorModeState {
        modeStates[mode] ?? TutorModeState()
    }

    private func updateState(
        _ mode: TutorMode,
        _ mutate: (inout TutorModeState) -> Void
    ) {
        var current = modeStates[mode] ?? TutorModeState()
        mutate(&current)
        modeStates[mode] = current
    }

    func switchMode(
        _ newMode: TutorMode
    ) {
        guard newMode != mode else {
            return
        }

        if isThinking {
            cancelRequest()
        }

        mode = newMode
    }

    // MARK: - Image lifecycle

    func importImage(
        _ url: URL
    ) async {
        await startImageImport {
            try await DocumentImporter.importImage(from: url)
        }
    }

    func pasteImage() {
        let rawData: Data

        do {
            rawData = try DocumentImporter.clipboardImageData()
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        if mode != .grade {
            switchMode(.grade)
        }

        Task { @MainActor [weak self] in
            await self?.startImageImport {
                try await DocumentImporter.normalizedImage(
                    from: rawData
                )
            }
        }
    }

    func setWorkImage(
        _ data: Data
    ) {
        cancelImageImport()
        replaceWorkImage(with: data)
    }

    func removeWorkImage() {
        cancelImageImport()
        replaceWorkImage(with: nil)
    }

    func cancelImageImport() {
        activeImageToken = nil
        imageImportTask?.cancel()
        imageImportTask = nil
        isImportingImage = false
    }

    private func startImageImport(
        _ operation: @escaping @Sendable () async throws -> Data
    ) async {
        let token = UUID()

        activeImageToken = token
        imageImportTask?.cancel()
        isImportingImage = true

        let task = Task { @MainActor [weak self] in
            do {
                let data = try await operation()

                guard
                    let self,
                    !Task.isCancelled,
                    self.activeImageToken == token,
                    self.session != nil
                else {
                    return
                }

                self.activeImageToken = nil
                self.imageImportTask = nil
                self.isImportingImage = false
                self.replaceWorkImage(with: data)
            } catch is CancellationError {
                guard let self, self.activeImageToken == token else {
                    return
                }

                self.activeImageToken = nil
                self.imageImportTask = nil
                self.isImportingImage = false
            } catch {
                guard
                    let self,
                    self.activeImageToken == token,
                    self.session != nil
                else {
                    return
                }

                self.activeImageToken = nil
                self.imageImportTask = nil
                self.isImportingImage = false

                if !Task.isCancelled {
                    self.errorMessage = error.localizedDescription
                }
            }
        }

        imageImportTask = task
        await task.value
    }

    private func replaceWorkImage(
        with data: Data?
    ) {
        cancelGradeRequestIfNeeded()
        imageRevision = UUID()

        updateState(.grade) {
            $0.workImage = data
            $0.completedResponse = ""
            $0.messages = []
        }
    }

    private func cancelGradeRequestIfNeeded() {
        if isThinking, activeRequestMode == .grade {
            cancelRequest()
        }
    }

    // MARK: - Prompt handling

    func cancelRequest() {
        let wasActive = isThinking
        let canceledMode = activeRequestMode
        let submittedPrompt = activeRequestPrompt

        requestID = UUID()
        currentTask?.cancel()
        currentTask = nil

        isThinking = false
        activeRequestMode = nil
        activeRequestPrompt = nil
        resetStream()

        if wasActive, let canceledMode {
            restorePromptAfterFailure(
                mode: canceledMode,
                submittedPrompt: submittedPrompt
            )
        }
    }

    func restoreRecoverablePrompt() {
        let currentMode = mode

        guard
            let saved = state(currentMode).recoverablePrompt
        else {
            return
        }

        updateState(currentMode) {
            $0.draft = saved
            $0.recoverablePrompt = nil
        }
    }

    private func restorePromptAfterFailure(
        mode: TutorMode,
        submittedPrompt: String?
    ) {
        guard let submittedPrompt else {
            return
        }

        let currentDraft = state(mode).draft

        if currentDraft.isEmpty {
            updateState(mode) {
                $0.draft = submittedPrompt
                $0.recoverablePrompt = nil
            }
        } else if currentDraft != submittedPrompt {
            updateState(mode) {
                $0.recoverablePrompt = submittedPrompt
            }
        }
    }

    private func finalizePromptAfterSuccess(
        mode: TutorMode,
        submittedPrompt: String?
    ) {
        guard let submittedPrompt else {
            return
        }

        updateState(mode) {
            if $0.draft == submittedPrompt {
                $0.draft = ""
            }

            $0.recoverablePrompt = nil
        }
    }

    // MARK: - AI requests

    private func retrievalReference(
        for snapshot: StudyReferenceSnapshot,
        query: String
    ) throws -> String {
        let personalBudget = snapshot.documents.isEmpty
            ? 8_000
            : 3_500
        let personalExcerpts = snapshot.personalExcerpts(
            query: query,
            limit: 3,
            maxCharacters: personalBudget
        )

        var excerpts = personalExcerpts

        if !library.documents.isEmpty {
            let used = excerpts.reduce(0) {
                $0 + $1.text.count
            }
            let remaining = max(
                1_000,
                StudyRetrieval.maximumReferenceCharacters
                    - used
                    - 1_200
            )
            let libraryExcerpts = try library.search(
                query: query,
                limit: StudyRetrieval.maximumExcerptCount,
                maxCharacters: remaining
            )

            excerpts.append(contentsOf: libraryExcerpts)
        }

        let formatted = StudyRetrieval.format(
            excerpts: excerpts,
            maxCharacters:
                StudyRetrieval.maximumReferenceCharacters
        )

        return formatted.isEmpty
            ? "No reference excerpts are available for this question."
            : formatted
    }

    func ask() {
        guard !isThinking else {
            return
        }

        guard
            let session,
            let snapshot = referenceSnapshot
        else {
            errorMessage = "Start a focus session before asking the tutor."
            return
        }

        let selectedMode = mode
        let currentState = state(selectedMode)
        let rawDraft = currentState.draft
        let cleaned = rawDraft.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        let message: String
        var retrievalQuery = ""

        switch selectedMode {
        case .grade:
            guard currentState.workImage != nil else {
                errorMessage = "Add a photo of your work first."
                return
            }

            message = cleaned.isEmpty
                ? "Please grade my handwritten work."
                : cleaned
            retrievalQuery = cleaned

        case .quiz:
            guard snapshot.hasContent else {
                errorMessage = "Quiz Me needs study material. Add files or notes before your next session."
                return
            }

            let earlier = StudyOrdering.recentFlashcards(
                from: session.flashcards,
                limit: 5
            )
            .map(\.front)
            .joined(separator: "\n")

            message = """
            Create a new question.
            Avoid repeating these questions:
            \(earlier)
            """
            retrievalQuery = earlier

        case .explain:
            guard !cleaned.isEmpty else {
                errorMessage = "Write a question about your notes first."
                return
            }

            message = cleaned
            retrievalQuery = cleaned

        case .feynman:
            guard !cleaned.isEmpty else {
                errorMessage = "Write your explanation from memory first."
                return
            }

            message = """
            Here is my explanation from memory:

            \(cleaned)
            """
            retrievalQuery = cleaned

        }

        if selectedMode != .quiz {
            let historyQuery = currentState.messages
                .suffix(6)
                .map(\.text)
                .joined(separator: "\n")
            retrievalQuery = [
                retrievalQuery,
                historyQuery
            ]
            .filter {
                !$0.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty
            }
            .joined(separator: "\n")
        }

        guard
            let sessionProvider = AIProvider(
                rawValue: session.provider
            )
        else {
            errorMessage = "The session provider is unavailable."
            return
        }

        let sessionModel: String

        do {
            sessionModel = try AIProvider.validatedModelIdentifier(
                session.model,
                for: sessionProvider
            )
        } catch {
            errorMessage = AIError.invalidModel.errorDescription
            return
        }

        let referenceNotes: String

        do {
            referenceNotes = try retrievalReference(
                for: snapshot,
                query: retrievalQuery
            )
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        let image = selectedMode == .grade
            ? currentState.workImage
            : nil
        let outboundHistory: [TutorMessage] = selectedMode == .quiz
            ? []
            : TutorConversation.outboundHistory(
                from: currentState.messages
            )
        let conversationUserText = selectedMode == .feynman
            ? cleaned
            : message

        let input = AIRequest(
            provider: sessionProvider,
            model: sessionModel,
            system: selectedMode.instructions,
            prompt: message,
            referenceNotes: referenceNotes,
            imageJPEG: image,
            history: outboundHistory
        )

        let id = UUID()
        let submittedPrompt = selectedMode == .quiz
            ? nil
            : rawDraft
        let sessionID = session.id
        let revisionAtStart = imageRevision

        requestID = id
        activeRequestPrompt = submittedPrompt
        activeRequestMode = selectedMode
        isThinking = true
        errorMessage = nil
        resetStream()

        updateState(selectedMode) {
            $0.completedResponse = ""

            if selectedMode == .quiz {
                $0.question = nil
                $0.selectedAnswer = nil
                $0.currentFlashcardID = nil
                $0.reportedConfidence = 0
            }
        }

        let historyCharacters = outboundHistory.reduce(0) {
            $0 + $1.text.count
        }

        estimatedInputTokens += max(
            1,
            (
                message.count
                + referenceNotes.count
                + selectedMode.instructions.count
                + historyCharacters
            ) / 4
        )

        if image != nil {
            estimatedInputTokens += 1_000
        }

        currentTask = Task { @MainActor [weak self] in
            guard let self else {
                return
            }

            defer {
                if self.requestID == id {
                    self.isThinking = false
                    self.currentTask = nil
                    self.activeRequestMode = nil
                    self.activeRequestPrompt = nil
                    self.resetStream()
                }
            }

            do {
                for try await fragment in self.aiService.stream(input) {
                    try Task.checkCancellation()

                    guard
                        self.requestID == id,
                        self.activeRequestMode == selectedMode
                    else {
                        return
                    }

                    self.receive(fragment, requestID: id)
                }

                try Task.checkCancellation()

                guard
                    self.requestID == id,
                    self.activeRequestMode == selectedMode
                else {
                    return
                }

                let fullResponse = self.streamBuffer

                guard !fullResponse.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty else {
                    throw AIError.emptyResponse
                }

                guard
                    let currentSession = self.session,
                    currentSession.id == sessionID
                else {
                    return
                }

                switch selectedMode {
                case .quiz:
                    let decoded = try QuizDecoder.decode(
                        fullResponse
                    )

                    self.updateState(.quiz) {
                        $0.question = decoded
                        $0.selectedAnswer = nil
                        $0.currentFlashcardID = nil
                        $0.reportedConfidence = 0
                        $0.completedResponse = ""
                    }

                case .grade:
                    guard
                        let image,
                        self.state(.grade).workImage == image,
                        self.imageRevision == revisionAtStart
                    else {
                        return
                    }

                    self.updateState(.grade) {
                        $0.completedResponse = fullResponse
                    }

                    let submission = WorkSubmission(
                        imageData: image,
                        feedback: fullResponse
                    )

                    currentSession.submissions.append(submission)
                    self.saveSessionCheckpoint()

                case .explain, .feynman:
                    self.updateState(selectedMode) {
                        $0.completedResponse = fullResponse
                    }
                }

                if selectedMode != .quiz {
                    let userMessage = TutorMessage(
                        role: .user,
                        text: conversationUserText
                    )
                    let assistantMessage = TutorMessage(
                        role: .assistant,
                        text: fullResponse
                    )

                    self.updateState(selectedMode) {
                        $0.messages.append(userMessage)
                        $0.messages.append(assistantMessage)
                    }
                }

                self.estimatedOutputTokens += max(
                    1,
                    fullResponse.count / 4
                )

                self.finalizePromptAfterSuccess(
                    mode: selectedMode,
                    submittedPrompt: submittedPrompt
                )

            } catch is CancellationError {
                guard self.requestID == id else {
                    return
                }

                self.restorePromptAfterFailure(
                    mode: selectedMode,
                    submittedPrompt: submittedPrompt
                )

            } catch {
                guard self.requestID == id else {
                    return
                }

                self.errorMessage = Self.message(for: error)
                self.restorePromptAfterFailure(
                    mode: selectedMode,
                    submittedPrompt: submittedPrompt
                )
            }
        }
    }

    /// Publishes streamed text at most every 50 ms; one view update per token
    /// makes long answers stutter.
    private func receive(_ fragment: String, requestID id: UUID) {
        streamBuffer += fragment

        guard streamFlushTask == nil else {
            return
        }

        streamingResponse = streamBuffer
        streamFlushTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 50_000_000)

            guard let self, !Task.isCancelled, self.requestID == id else {
                return
            }

            self.streamFlushTask = nil
            self.streamingResponse = self.streamBuffer
        }
    }

    private func resetStream() {
        streamFlushTask?.cancel()
        streamFlushTask = nil
        streamBuffer = ""
        streamingResponse = ""
    }

    private static func message(
        for error: Error
    ) -> String {
        if let error = error as? QuizDecodingError {
            return "The quiz question could not be used: \(error.localizedDescription) Choose Generate question to try again."
        }

        if let error = error as? AIError {
            return error.errorDescription
                ?? "The AI request failed."
        }

        return error.localizedDescription
    }

    // MARK: - Quiz answering

    func answer(
        _ index: Int
    ) {
        guard mode == .quiz else {
            return
        }

        guard
            let session,
            let question = state(.quiz).question,
            state(.quiz).selectedAnswer == nil,
            question.options.indices.contains(index)
        else {
            return
        }

        updateState(.quiz) {
            $0.selectedAnswer = index
        }

        let correct = index == question.correctIndex

        session.totalAnswers += 1

        if correct {
            session.correctAnswers += 1
        }

        let card = Flashcard(
            front: question.question,
            back: """
            \(question.options[question.correctIndex])

            \(question.explanation)
            """,
            concept: question.concept,
            answeredCorrectly: correct
        )

        session.flashcards.append(card)

        updateState(.quiz) {
            $0.currentFlashcardID = card.id
            $0.reportedConfidence = 0
        }

        saveSessionCheckpoint()
    }

    func setConfidence(
        _ value: Int
    ) {
        guard (1...3).contains(value) else {
            return
        }

        guard
            mode == .quiz,
            let quizState = modeStates[.quiz],
            quizState.selectedAnswer != nil,
            let cardID = quizState.currentFlashcardID,
            let session,
            let card = session.flashcards.first(where: {
                $0.id == cardID
            })
        else {
            return
        }

        guard card.confidence != value else {
            return
        }

        card.confidence = value

        updateState(.quiz) {
            $0.reportedConfidence = value
        }

        saveSessionCheckpoint()
    }

    // MARK: - Workspace shortcuts

    func handleWorkspaceShortcut(
        _ shortcut: WorkspaceShortcut
    ) -> Bool {
        guard
            lock.isActive,
            !lock.showEmergencyExit,
            session != nil
        else {
            return false
        }

        let firstResponder = NSApp.keyWindow?.firstResponder
        let textView = firstResponder as? NSTextView
        let isEditingText = textView?.isEditable == true

        switch shortcut {
        case .selectMode(let newMode):
            if showScratchpad, isEditingText {
                return false
            }

            switchMode(newMode)
            return true

        case .toggleScratchpad:
            showScratchpad.toggle()
            return true

        case .pasteImage:
            // Ordinary text editing keeps its normal paste behavior.
            if isEditingText {
                return false
            }

            let pasteboard = NSPasteboard.general

            guard pasteboard.canReadObject(
                forClasses: [NSImage.self],
                options: nil
            ) else {
                return false
            }

            pasteImage()
            return true

        case .explainSelection:
            if showScratchpad, isEditingText {
                return false
            }

            guard mode != .feynman else {
                return false
            }

            guard
                let reader = firstResponder as? NotesReaderTextView,
                !reader.isEditable,
                reader.window != nil
            else {
                return false
            }

            let range = reader.selectedRange()
            let length = (reader.string as NSString).length

            guard
                range.length > 0,
                range.location != NSNotFound,
                range.location + range.length <= length
            else {
                return false
            }

            let selected = (reader.string as NSString)
                .substring(with: range)

            guard !selected.trimmingCharacters(
                in: .whitespacesAndNewlines
            ).isEmpty else {
                return false
            }

            switchMode(.explain)

            updateState(.explain) {
                $0.draft = """
                Explain this excerpt from my notes:

                \(selected)
                """
                $0.recoverablePrompt = nil
            }

            ask()
            return true
        }
    }
}
