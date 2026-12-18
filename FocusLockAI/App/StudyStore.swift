import SwiftUI
import SwiftData
import Observation
import AppKit

@MainActor
@Observable
final class StudyStore {
    let lock = WindowLockManager()

    var documents: [ImportedDocument] = []

    var pastedNotes = ""

    var durationMinutes = 50

    var provider: AIProvider = .openAI

    var model = AIProvider.openAI.defaultModel

    var mode: TutorMode = .grade

    var prompt = ""

    var response = ""

    var workImage: Data?

    var isThinking = false

    var question: StudyQuestion?

    var selectedAnswer: Int?

    var scratchpad = ""

    var showScratchpad = false

    var session: StudySession?

    var summary: StudySession?

    var errorMessage: String?

    var estimatedInputTokens = 0
    var estimatedOutputTokens = 0

    @ObservationIgnored
    private var currentTask: Task<Void, Never>?

    @ObservationIgnored
    private var requestID = UUID()

    var referenceText: String {
        var sections = documents.map {
            "# \($0.title)\n\n\($0.text)"
        }

        if !pastedNotes.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty {
            sections.append(
                "# Personal Notes\n\n\(pastedNotes)"
            )
        }

        return sections.joined(
            separator: "\n\n---\n\n"
        )
    }

    var hasNotes: Bool {
        !referenceText.isEmpty
    }

    var estimatedCost: String {
        let input = Double(estimatedInputTokens)
        let output = Double(estimatedOutputTokens)

        let estimate: Double

        switch provider {
        case .openAI:
            estimate =
                (input * 2.50 + output * 10.0)
                / 1_000_000

        case .anthropic:
            estimate =
                (input * 3.0 + output * 15.0)
                / 1_000_000

        case .gemini:
            estimate =
                (input * 0.30 + output * 2.50)
                / 1_000_000

        case .ollama:
            estimate = 0
        }

        return String(
            format: "~$%.3f",
            estimate
        )
    }

    func selectProvider(
        _ provider: AIProvider
    ) {
        self.provider = provider
        model = provider.defaultModel
    }

    func importDocuments(
        _ urls: [URL]
    ) async {
        for url in urls {
            do {
                let file = try await Task.detached(
                    priority: .userInitiated
                ) {
                    try DocumentImporter.document(
                        from: url
                    )
                }.value

                documents.append(file)

            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func importImage(
        _ url: URL
    ) async {
        do {
            workImage = try await Task.detached(
                priority: .userInitiated
            ) {
                try DocumentImporter.image(from: url)
            }.value

            mode = .grade

        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func pasteImage() {
        do {
            workImage =
                try DocumentImporter.clipboardImage()

            mode = .grade

        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func begin(
        context: ModelContext
    ) async {
        guard !lock.isActive else {
            return
        }

        guard hasNotes else {
            errorMessage = "Add study materials first."
            return
        }

        if provider.requiresAPIKey {
            do {
                let exists =
                    try await KeychainHelper.shared.contains(
                        account: provider.keychainAccount
                    )

                guard exists else {
                    errorMessage =
                        "Add your \(provider.rawValue) API key."
                    return
                }

            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }

        let newSession = StudySession(
            plannedSeconds: durationMinutes * 60,
            provider: provider.rawValue,
            model: model
        )

        for document in documents {
            newSession.notes.append(
                StudyNote(
                    title: document.title,
                    content: document.text
                )
            )
        }

        if !pastedNotes.isEmpty {
            newSession.notes.append(
                StudyNote(
                    title: "Personal Notes",
                    content: pastedNotes
                )
            )
        }

        context.insert(newSession)

        do {
            try context.save()
        } catch {
            context.delete(newSession)
            errorMessage = error.localizedDescription
            return
        }

        session = newSession

        summary = nil

        prompt = ""
        response = ""
        scratchpad = ""

        workImage = nil
        question = nil
        selectedAnswer = nil

        estimatedInputTokens = 0
        estimatedOutputTokens = 0

        mode = .grade

        lock.start(
            duration: durationMinutes * 60
        ) {
            LockedWorkspaceView(store: self)
                .modelContext(context)

        } onFinish: { [weak self] completed, focused in

            guard let self else {
                return
            }

            self.cancelRequest()

            newSession.completed = completed
            newSession.focusedSeconds = focused
            newSession.endedAt = Date()
            newSession.scratchpad = self.scratchpad

            do {
                try context.save()
            } catch {
                self.errorMessage =
                    error.localizedDescription
            }

            self.showScratchpad = false

            self.session = nil
            self.summary = newSession
        }
    }

    func switchMode(
        _ newMode: TutorMode
    ) {
        guard newMode != mode else {
            return
        }

        cancelRequest()

        mode = newMode

        response = ""
        prompt = ""
        question = nil
        selectedAnswer = nil
    }

    func cancelRequest() {
        requestID = UUID()

        currentTask?.cancel()
        currentTask = nil

        isThinking = false
    }

    func ask() {
        guard !isThinking else {
            return
        }

        let selectedMode = mode

        let cleaned = prompt.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        let message: String

        switch selectedMode {
        case .grade:
            guard workImage != nil else {
                errorMessage =
                    "Add a photo of your work first."
                return
            }

            message = cleaned.isEmpty
                ? "Please grade my handwritten work."
                : cleaned

        case .quiz:
            let earlier = session?.flashcards
                .suffix(5)
                .map(\.front)
                .joined(separator: "\n") ?? ""

            message = """
            Create a new question.
            Avoid repeating these questions:
            \(earlier)
            """

        case .explain:
            guard !cleaned.isEmpty else {
                return
            }

            message = cleaned

        case .feynman:
            guard !cleaned.isEmpty else {
                return
            }

            message = """
            Here is my explanation from memory:

            \(cleaned)
            """

        }

        let notes = referenceText

        guard notes.count <= 100_000 else {
            errorMessage = """
            This session contains over 100,000 characters. \
            Reduce the reference material for this version.
            """

            return
        }

        let image = selectedMode == .grade
            ? workImage
            : nil

        let input = AIRequest(
            provider: provider,
            model: model,
            system: selectedMode.instructions,
            prompt: message,
            referenceNotes: notes,
            imageJPEG: image
        )

        prompt = ""
        response = ""

        selectedAnswer = nil

        if selectedMode == .quiz {
            question = nil
        }

        isThinking = true

        let id = UUID()

        requestID = id

        estimatedInputTokens += max(
            1,
            (
                message.count
                + notes.count
                + selectedMode.instructions.count
            ) / 4
        )

        if image != nil {
            estimatedInputTokens += 1_000
        }

        currentTask = Task { [weak self] in
            guard let self else {
                return
            }

            defer {
                if self.requestID == id {
                    self.isThinking = false
                    self.currentTask = nil
                }
            }

            do {
                let stream =
                    StreamingAIService.shared.stream(
                        input
                    )

                for try await fragment in stream {
                    try Task.checkCancellation()

                    guard self.requestID == id else {
                        return
                    }

                    self.response += fragment
                }

                guard self.requestID == id else {
                    return
                }

                self.estimatedOutputTokens += max(
                    1,
                    self.response.count / 4
                )

                if selectedMode == .quiz {
                    try self.decodeQuestion(
                        self.response
                    )
                }

                if selectedMode == .grade {
                    let submission = WorkSubmission(
                        imageData: image,
                        feedback: self.response
                    )

                    self.session?.submissions.append(
                        submission
                    )
                }

            } catch is CancellationError {
                return

            } catch {
                guard self.requestID == id else {
                    return
                }

                self.errorMessage =
                    error.localizedDescription
            }
        }
    }

    private func decodeQuestion(
        _ text: String
    ) throws {
        var cleaned = text
            .replacingOccurrences(
                of: "```json",
                with: ""
            )
            .replacingOccurrences(
                of: "```",
                with: ""
            )
            .trimmingCharacters(
                in: .whitespacesAndNewlines
            )

        if let first = cleaned.firstIndex(of: "{"),
           let last = cleaned.lastIndex(of: "}"),
           first < last {
            cleaned = String(cleaned[first...last])
        }

        let decoded = try JSONDecoder().decode(
            StudyQuestion.self,
            from: Data(cleaned.utf8)
        )

        guard
            decoded.options.count == 4,
            decoded.options.indices.contains(
                decoded.correctIndex
            )
        else {
            throw AIError.invalidResponse
        }

        question = decoded
    }

    func answer(
        _ index: Int
    ) {
        guard
            let question,
            selectedAnswer == nil,
            question.options.indices.contains(index)
        else {
            return
        }

        selectedAnswer = index

        let correct = index == question.correctIndex

        session?.totalAnswers += 1

        if correct {
            session?.correctAnswers += 1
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

        session?.flashcards.append(card)
    }
}
