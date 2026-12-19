import XCTest
import SwiftData
@testable import FocusLockAI

@MainActor
final class StudyStoreTutorTests: XCTestCase {
    private func startSession(
        _ harness: StoreHarness,
        documents: [ImportedDocument] = [
            ImportedDocument(title: "Math", text: "2 + 2 = 4")
        ]
    ) async throws {
        try addTestDocuments(documents, to: harness.store)
        harness.store.durationMinutes = 25

        let started = await harness.store.begin(context: harness.context)

        XCTAssertTrue(started)
        XCTAssertNotNil(harness.store.session)
    }

    private func quizJSON(
        question: String,
        options: [String],
        correctIndex: Int,
        explanation: String,
        concept: String
    ) -> String {
        let object: [String: Any] = [
            "question": question,
            "options": options,
            "correctIndex": correctIndex,
            "explanation": explanation,
            "concept": concept
        ]

        let data = try! JSONSerialization.data(withJSONObject: object)
        return String(data: data, encoding: .utf8)!
    }

    private func split(_ text: String) -> [String] {
        let midpoint = text.index(
            text.startIndex,
            offsetBy: text.count / 2
        )

        return [
            String(text[..<midpoint]),
            String(text[midpoint...])
        ]
    }

    // MARK: - Explain / Feynman / mode state

    func testExplainRequestUsesSnapshotAndIsolatesModeState() async throws {
        let harness = try makeStoreHarness()
        harness.fake.handler = { _ in
            TestStreams.fragments(["The answer ", "is 4."])
        }

        try await startSession(harness)

        harness.store.switchMode(.quiz)
        harness.store.prompt = "Quiz draft"

        harness.store.switchMode(.feynman)
        harness.store.prompt = "Feynman draft"

        harness.store.switchMode(.explain)
        XCTAssertEqual(harness.store.prompt, "")
        XCTAssertEqual(harness.store.response, "")

        harness.store.prompt = "Why is 2 + 2 = 4?"
        let snapshotText = harness.store.referenceText

        XCTAssertTrue(snapshotText.contains("# Study Library"))
        XCTAssertTrue(snapshotText.contains("- Math"))
        XCTAssertFalse(snapshotText.contains("2 + 2 = 4"))

        harness.store.ask()

        XCTAssertTrue(harness.store.isThinking)

        await waitUntil("explain response") {
            !harness.store.isThinking
                && harness.store.response == "The answer is 4."
        }

        XCTAssertEqual(harness.fake.requests.count, 1)

        let request = try XCTUnwrap(harness.fake.requests.first)

        XCTAssertEqual(request.provider, .openAI)
        XCTAssertEqual(request.model, "gpt-4o")
        XCTAssertEqual(request.system, TutorMode.explain.instructions)
        XCTAssertEqual(request.prompt, "Why is 2 + 2 = 4?")
        XCTAssertTrue(request.referenceNotes.contains("# Math"))
        XCTAssertTrue(request.referenceNotes.contains("2 + 2 = 4"))
        XCTAssertTrue(
            request.referenceNotes.contains(
                "[Source: Math, Document]"
            )
        )
        XCTAssertLessThanOrEqual(
            request.referenceNotes.count,
            StudyRetrieval.maximumReferenceCharacters
        )
        XCTAssertNil(request.imageJPEG)

        XCTAssertEqual(harness.store.mode, .explain)
        XCTAssertEqual(harness.store.response, "The answer is 4.")
        XCTAssertEqual(harness.store.prompt, "")
        XCTAssertNil(harness.store.recoverablePrompt)
        XCTAssertGreaterThan(harness.store.estimatedInputTokens, 0)
        XCTAssertEqual(harness.store.estimatedOutputTokens, 4)
        XCTAssertTrue(harness.store.usageLabel.contains("out tokens"))

        // Each mode keeps its own draft and response.
        harness.store.switchMode(.quiz)
        XCTAssertEqual(harness.store.prompt, "Quiz draft")
        XCTAssertEqual(harness.store.response, "")

        harness.store.switchMode(.feynman)
        XCTAssertEqual(harness.store.prompt, "Feynman draft")
        XCTAssertEqual(harness.store.response, "")

        harness.store.switchMode(.explain)
        XCTAssertEqual(harness.store.prompt, "")
        XCTAssertEqual(harness.store.response, "The answer is 4.")
    }

    func testFeynmanWrapsExplanationAndModeInputsAreValidated() async throws {
        let harness = try makeStoreHarness()

        try await startSession(harness)

        // Grade requires an image.
        harness.store.ask()
        XCTAssertEqual(
            harness.store.errorMessage,
            "Add a photo of your work first."
        )
        XCTAssertTrue(harness.fake.requests.isEmpty)

        // Explain requires a non-empty question.
        harness.store.errorMessage = nil
        harness.store.switchMode(.explain)
        harness.store.prompt = "   \n "

        harness.store.ask()
        XCTAssertEqual(
            harness.store.errorMessage,
            "Write a question about your notes first."
        )
        XCTAssertTrue(harness.fake.requests.isEmpty)

        // Feynman requires an explanation.
        harness.store.errorMessage = nil
        harness.store.switchMode(.feynman)
        harness.store.prompt = ""

        harness.store.ask()
        XCTAssertEqual(
            harness.store.errorMessage,
            "Write your explanation from memory first."
        )
        XCTAssertTrue(harness.fake.requests.isEmpty)

        // Valid Feynman explanation is wrapped for the tutor.
        harness.store.errorMessage = nil
        harness.fake.handler = { _ in
            TestStreams.fragments(["Clear explanation."])
        }
        harness.store.prompt = "Gravity pulls masses together."

        harness.store.ask()

        await waitUntil("feynman response") {
            !harness.store.isThinking
                && harness.store.response == "Clear explanation."
        }

        let request = try XCTUnwrap(harness.fake.requests.first)

        XCTAssertEqual(request.system, TutorMode.feynman.instructions)
        XCTAssertTrue(
            request.prompt.contains("Here is my explanation from memory:")
        )
        XCTAssertTrue(
            request.prompt.contains("Gravity pulls masses together.")
        )
        XCTAssertNil(request.imageJPEG)
        XCTAssertEqual(harness.store.prompt, "")
        XCTAssertNil(harness.store.errorMessage)
        XCTAssertGreaterThan(harness.store.estimatedOutputTokens, 0)
    }

    func testAskWithoutSessionReportsError() {
        let store = makeTestStore()

        store.ask()

        XCTAssertEqual(
            store.errorMessage,
            "Start a focus session before asking the tutor."
        )
        XCTAssertFalse(store.isThinking)

        store.cancelRequest()
        store.restoreRecoverablePrompt()

        XCTAssertFalse(store.isThinking)
        XCTAssertEqual(store.prompt, "")
        XCTAssertNil(store.recoverablePrompt)
    }

    // MARK: - Grade flow

    func testGradeStoresSubmissionAndRemovingImageInvalidatesFeedback() async throws {
        let harness = try makeStoreHarness()
        harness.fake.handler = { _ in
            TestStreams.fragments(["Good ", "work"])
        }

        try await startSession(harness)

        harness.store.setWorkImage(Data([1, 2, 3]))
        XCTAssertEqual(harness.store.workImage, Data([1, 2, 3]))

        harness.store.ask()

        await waitUntil("grade response") {
            !harness.store.isThinking
                && harness.store.response == "Good work"
        }

        XCTAssertEqual(harness.fake.requests.count, 1)

        let firstRequest = try XCTUnwrap(harness.fake.requests.first)

        XCTAssertEqual(firstRequest.provider, .openAI)
        XCTAssertEqual(firstRequest.model, "gpt-4o")
        XCTAssertEqual(firstRequest.system, TutorMode.grade.instructions)
        XCTAssertEqual(
            firstRequest.prompt,
            "Please grade my handwritten work."
        )
        XCTAssertEqual(firstRequest.imageJPEG, Data([1, 2, 3]))
        XCTAssertTrue(firstRequest.referenceNotes.contains("# Math"))

        let session = try XCTUnwrap(harness.store.session)

        XCTAssertEqual(session.submissions.count, 1)
        XCTAssertEqual(session.submissions.first?.imageData, Data([1, 2, 3]))
        XCTAssertEqual(session.submissions.first?.feedback, "Good work")
        XCTAssertEqual(harness.store.prompt, "")
        XCTAssertGreaterThan(harness.store.estimatedInputTokens, 1_000)
        XCTAssertEqual(harness.store.estimatedOutputTokens, 2)

        // Removing the image clears stale grade feedback immediately.
        harness.store.removeWorkImage()

        XCTAssertNil(harness.store.workImage)
        XCTAssertEqual(harness.store.response, "")
        XCTAssertEqual(session.submissions.count, 1)

        // A second grade with a custom prompt.
        harness.store.setWorkImage(Data([4, 5]))
        harness.store.prompt = "Check problem 2"
        harness.fake.handler = { _ in
            TestStreams.fragments(["Second"])
        }

        harness.store.ask()

        await waitUntil("second grade response") {
            !harness.store.isThinking
                && harness.store.response == "Second"
        }

        XCTAssertEqual(harness.fake.requests.count, 2)
        XCTAssertEqual(harness.fake.requests.last?.prompt, "Check problem 2")
        XCTAssertEqual(harness.fake.requests.last?.imageJPEG, Data([4, 5]))
        XCTAssertEqual(harness.store.prompt, "")
        XCTAssertEqual(session.submissions.count, 2)
        XCTAssertTrue(
            session.submissions.contains(where: { $0.feedback == "Good work" })
        )
        // SwiftData relationships are unordered; match the new submission by value.
        XCTAssertTrue(
            session.submissions.contains(where: {
                $0.feedback == "Second" && $0.imageData == Data([4, 5])
            })
        )

        // Removing the image while grading is in flight discards the stale result.
        let gate = StreamGate()
        harness.fake.handler = { _ in gate.stream }
        harness.store.setWorkImage(Data([9, 9]))
        harness.store.prompt = "Will be invalidated"
        harness.store.ask()

        await waitUntil("third grade request") {
            harness.fake.requests.count == 3
        }

        XCTAssertTrue(harness.store.isThinking)

        harness.store.removeWorkImage()
        XCTAssertFalse(harness.store.isThinking)
        XCTAssertNil(harness.store.workImage)

        gate.yield("Stale feedback")
        gate.finish()

        try? await Task.sleep(nanoseconds: 80_000_000)

        XCTAssertEqual(harness.store.response, "")
        XCTAssertNil(harness.store.workImage)
        XCTAssertEqual(session.submissions.count, 2)
        XCTAssertNil(harness.store.errorMessage)
        XCTAssertEqual(harness.store.prompt, "Will be invalidated")
    }

    // MARK: - Cancellation & prompt recovery

    func testSwitchingModesCancelsInFlightRequest() async throws {
        let harness = try makeStoreHarness()
        try await startSession(harness)

        let gate = StreamGate()
        harness.fake.handler = { _ in gate.stream }

        harness.store.switchMode(.explain)
        harness.store.prompt = "Ongoing"

        harness.store.ask()

        await waitUntil("explain request started") {
            harness.fake.requests.count == 1
                && harness.store.isThinking
        }

        XCTAssertEqual(harness.store.activeRequestMode, .explain)

        harness.store.switchMode(.quiz)

        XCTAssertEqual(harness.store.mode, .quiz)
        XCTAssertFalse(harness.store.isThinking)
        XCTAssertNil(harness.store.activeRequestMode)

        gate.yield("Late response")
        gate.finish()

        try? await Task.sleep(nanoseconds: 80_000_000)

        XCTAssertEqual(harness.store.mode, .quiz)
        XCTAssertEqual(harness.store.question, nil)
        XCTAssertEqual(harness.store.response, "")

        harness.store.switchMode(.explain)

        XCTAssertEqual(harness.store.prompt, "Ongoing")
        XCTAssertEqual(harness.store.response, "")
        XCTAssertNil(harness.store.errorMessage)
    }

    func testCancelAndFailureRestorePromptsWithoutLosingEdits() async throws {
        let harness = try makeStoreHarness()
        try await startSession(harness)

        harness.store.switchMode(.explain)

        // 1. Cancel without editing restores the draft directly.
        let gate1 = StreamGate()
        harness.fake.handler = { _ in gate1.stream }
        harness.store.prompt = "Explain gravity"

        harness.store.ask()

        await waitUntil("gate1 request") {
            harness.fake.requests.count == 1
                && harness.store.isThinking
        }

        harness.store.cancelRequest()

        XCTAssertFalse(harness.store.isThinking)
        XCTAssertEqual(harness.store.prompt, "Explain gravity")
        XCTAssertNil(harness.store.recoverablePrompt)

        gate1.yield("Late")
        gate1.finish()
        try? await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertEqual(harness.store.response, "")
        XCTAssertEqual(harness.store.prompt, "Explain gravity")

        // 2. Cancel after editing preserves both the edit and the submitted prompt.
        let gate2 = StreamGate()
        harness.fake.handler = { _ in gate2.stream }

        harness.store.ask()

        await waitUntil("gate2 request") {
            harness.fake.requests.count == 2
                && harness.store.isThinking
        }

        harness.store.prompt = "Edited question"
        harness.store.cancelRequest()

        XCTAssertEqual(harness.store.prompt, "Edited question")
        XCTAssertEqual(harness.store.recoverablePrompt, "Explain gravity")

        harness.store.restoreRecoverablePrompt()

        XCTAssertEqual(harness.store.prompt, "Explain gravity")
        XCTAssertNil(harness.store.recoverablePrompt)

        // Restoring again is harmless when there is nothing pending.
        harness.store.restoreRecoverablePrompt()
        XCTAssertEqual(harness.store.prompt, "Explain gravity")

        gate2.finish()
        try? await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertEqual(harness.store.response, "")

        // 3. Provider failure restores an unchanged draft.
        harness.fake.handler = { _ in
            TestStreams.failure(AIError.missingKey)
        }
        harness.store.prompt = "Fail prompt"

        harness.store.ask()

        await waitUntil("missing key failure") {
            !harness.store.isThinking
                && harness.store.errorMessage != nil
        }

        XCTAssertEqual(
            harness.store.errorMessage,
            AIError.missingKey.errorDescription
        )
        XCTAssertEqual(harness.store.prompt, "Fail prompt")
        XCTAssertNil(harness.store.recoverablePrompt)
        XCTAssertEqual(harness.store.response, "")

        harness.store.errorMessage = nil

        // 4. Failure after editing keeps the edit and offers the submitted prompt.
        let gate3 = StreamGate()
        harness.fake.handler = { _ in gate3.stream }
        harness.store.prompt = "Second failing prompt"

        harness.store.ask()

        await waitUntil("gate3 request") {
            harness.fake.requests.count == 4
                && harness.store.isThinking
        }

        harness.store.prompt = "Keep my edit"
        gate3.fail(AIError.rateLimited)

        await waitUntil("rate limit failure") {
            !harness.store.isThinking
                && harness.store.errorMessage == AIError.rateLimited.errorDescription
        }

        XCTAssertEqual(harness.store.prompt, "Keep my edit")
        XCTAssertEqual(
            harness.store.recoverablePrompt,
            "Second failing prompt"
        )

        harness.store.restoreRecoverablePrompt()

        XCTAssertEqual(harness.store.prompt, "Second failing prompt")
        XCTAssertNil(harness.store.recoverablePrompt)
        harness.store.errorMessage = nil

        // 5. Success after editing keeps the newly typed draft.
        let gate4 = StreamGate()
        harness.fake.handler = { _ in gate4.stream }
        harness.store.prompt = "Submitted prompt"

        harness.store.ask()

        await waitUntil("gate4 request") {
            harness.fake.requests.count == 5
                && harness.store.isThinking
        }

        harness.store.prompt = "Typed next"
        gate4.yield("Answer")
        gate4.finish()

        await waitUntil("gate4 success") {
            !harness.store.isThinking
                && harness.store.response == "Answer"
        }

        XCTAssertEqual(harness.store.prompt, "Typed next")
        XCTAssertNil(harness.store.recoverablePrompt)
        XCTAssertNil(harness.store.errorMessage)
    }

    // MARK: - Quiz flow

    func testQuizAnswerConfidenceIdentityAndRegeneration() async throws {
        let harness = try makeStoreHarness()
        try await startSession(harness)

        harness.store.switchMode(.quiz)

        let firstJSON = quizJSON(
            question: "What is 2 + 2?",
            options: ["3", "4", "5", "6"],
            correctIndex: 1,
            explanation: "Two plus two is four.",
            concept: "Addition"
        )
        harness.fake.handler = { _ in
            TestStreams.fragments(self.split(firstJSON))
        }

        harness.store.ask()

        await waitUntil("first quiz question") {
            harness.store.question?.question == "What is 2 + 2?"
                && !harness.store.isThinking
        }

        XCTAssertEqual(harness.fake.requests.count, 1)

        let firstRequest = try XCTUnwrap(harness.fake.requests.first)

        XCTAssertEqual(firstRequest.system, TutorMode.quiz.instructions)
        XCTAssertTrue(firstRequest.prompt.contains("Create a new question."))
        XCTAssertTrue(
            firstRequest.prompt.contains("Avoid repeating these questions:")
        )
        XCTAssertNil(firstRequest.imageJPEG)

        let firstQuestion = try XCTUnwrap(harness.store.question)

        XCTAssertEqual(firstQuestion.options, ["3", "4", "5", "6"])
        XCTAssertEqual(firstQuestion.correctIndex, 1)
        XCTAssertEqual(firstQuestion.explanation, "Two plus two is four.")
        XCTAssertEqual(firstQuestion.concept, "Addition")
        XCTAssertNil(harness.store.selectedAnswer)
        XCTAssertEqual(harness.store.currentConfidence, 0)

        let session = try XCTUnwrap(harness.store.session)

        XCTAssertEqual(session.totalAnswers, 0)
        XCTAssertEqual(session.correctAnswers, 0)
        XCTAssertTrue(session.flashcards.isEmpty)

        // Answering correctly creates one flashcard.
        harness.store.answer(1)

        XCTAssertEqual(harness.store.selectedAnswer, 1)
        XCTAssertEqual(session.totalAnswers, 1)
        XCTAssertEqual(session.correctAnswers, 1)
        XCTAssertEqual(session.flashcards.count, 1)

        let firstCard = try XCTUnwrap(session.flashcards.first)

        XCTAssertEqual(firstCard.front, "What is 2 + 2?")
        XCTAssertTrue(firstCard.back.contains("4"))
        XCTAssertTrue(firstCard.back.contains("Two plus two is four."))
        XCTAssertEqual(firstCard.concept, "Addition")
        XCTAssertTrue(firstCard.answeredCorrectly)
        XCTAssertEqual(firstCard.confidence, 0)
        XCTAssertEqual(harness.store.currentConfidence, 0)

        // A second tap on an answer is ignored.
        harness.store.answer(0)
        XCTAssertEqual(harness.store.selectedAnswer, 1)
        XCTAssertEqual(session.totalAnswers, 1)
        XCTAssertEqual(session.correctAnswers, 1)
        XCTAssertEqual(session.flashcards.count, 1)

        // Out-of-range confidence values are ignored.
        harness.store.setConfidence(0)
        harness.store.setConfidence(4)
        XCTAssertEqual(harness.store.currentConfidence, 0)
        XCTAssertEqual(firstCard.confidence, 0)

        // Confidence applies to the exact current flashcard and persists.
        harness.store.setConfidence(3)

        XCTAssertEqual(harness.store.currentConfidence, 3)
        XCTAssertEqual(firstCard.confidence, 3)
        XCTAssertEqual(
            StudyAnalytics.confidentConcepts(from: session.flashcards),
            ["Addition"]
        )

        let verificationContext = ModelContext(harness.container)
        let persistedFirst = try XCTUnwrap(
            try fetchAll(StudySession.self, in: verificationContext)
                .first?
                .flashcards
                .first
        )

        XCTAssertEqual(persistedFirst.id, firstCard.id)
        XCTAssertEqual(persistedFirst.confidence, 3)

        harness.store.setConfidence(2)
        XCTAssertEqual(harness.store.currentConfidence, 2)
        XCTAssertTrue(
            StudyAnalytics.confidentConcepts(from: session.flashcards).isEmpty
        )

        harness.store.setConfidence(3)
        XCTAssertEqual(harness.store.currentConfidence, 3)
        XCTAssertEqual(
            StudyAnalytics.confidentConcepts(from: session.flashcards),
            ["Addition"]
        )

        // Second question: previous questions are passed as avoidance context.
        let secondJSON = quizJSON(
            question: "What is 5 - 3?",
            options: ["2", "3", "4", "5"],
            correctIndex: 0,
            explanation: "Five minus three is two.",
            concept: "Subtraction"
        )
        harness.fake.handler = { _ in TestStreams.fragments([secondJSON]) }

        harness.store.ask()

        await waitUntil("second quiz question") {
            harness.store.question?.question == "What is 5 - 3?"
                && !harness.store.isThinking
        }

        XCTAssertNil(harness.store.selectedAnswer)
        XCTAssertEqual(harness.store.currentConfidence, 0)

        let secondRequest = try XCTUnwrap(harness.fake.requests.last)

        XCTAssertTrue(secondRequest.prompt.contains("What is 2 + 2?"))

        harness.store.answer(0)

        XCTAssertEqual(session.totalAnswers, 2)
        XCTAssertEqual(session.correctAnswers, 2)
        XCTAssertEqual(session.flashcards.count, 2)

        let secondCard = try XCTUnwrap(
            session.flashcards.first(where: { $0.concept == "Subtraction" })
        )

        XCTAssertTrue(secondCard.answeredCorrectly)
        XCTAssertEqual(secondCard.confidence, 0)
        XCTAssertEqual(harness.store.currentConfidence, 0)

        harness.store.setConfidence(1)

        XCTAssertEqual(harness.store.currentConfidence, 1)
        XCTAssertEqual(secondCard.confidence, 1)
        XCTAssertEqual(firstCard.confidence, 3)
        XCTAssertEqual(
            StudyAnalytics.confidentConcepts(from: session.flashcards),
            ["Addition"]
        )

        // Third question: a wrong answer never counts as confident.
        let thirdJSON = quizJSON(
            question: "What is 6 / 2?",
            options: ["2", "4", "3", "6"],
            correctIndex: 2,
            explanation: "Six divided by two is three.",
            concept: "Division"
        )
        harness.fake.handler = { _ in TestStreams.fragments([thirdJSON]) }

        harness.store.ask()

        await waitUntil("third quiz question") {
            harness.store.question?.question == "What is 6 / 2?"
                && !harness.store.isThinking
        }

        XCTAssertEqual(harness.store.currentConfidence, 0)

        harness.store.answer(0)

        XCTAssertEqual(session.totalAnswers, 3)
        XCTAssertEqual(session.correctAnswers, 2)
        XCTAssertEqual(session.accuracy, 2.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(session.flashcards.count, 3)

        let thirdCard = try XCTUnwrap(
            session.flashcards.first(where: { $0.concept == "Division" })
        )

        XCTAssertFalse(thirdCard.answeredCorrectly)
        XCTAssertEqual(thirdCard.confidence, 0)

        harness.store.setConfidence(3)

        XCTAssertEqual(harness.store.currentConfidence, 3)
        XCTAssertEqual(thirdCard.confidence, 3)
        XCTAssertEqual(firstCard.confidence, 3)
        XCTAssertEqual(secondCard.confidence, 1)
        XCTAssertTrue(firstCard.answeredCorrectly)
        XCTAssertEqual(
            StudyAnalytics.confidentConcepts(from: session.flashcards),
            ["Addition"]
        )

        // A malformed quiz response is rejected with a friendly retry message.
        harness.fake.handler = { _ in
            TestStreams.fragments(["not valid json"])
        }

        harness.store.ask()

        await waitUntil("malformed quiz error") {
            !harness.store.isThinking
                && harness.store.errorMessage != nil
        }

        let malformedMessage = try XCTUnwrap(harness.store.errorMessage)

        XCTAssertTrue(
            malformedMessage.contains("The quiz question could not be used:")
        )
        XCTAssertTrue(
            malformedMessage.contains("not valid JSON")
        )
        XCTAssertTrue(
            malformedMessage.contains("Choose Generate question to try again.")
        )
        XCTAssertNil(harness.store.question)
        XCTAssertNil(harness.store.selectedAnswer)
        XCTAssertEqual(harness.store.currentConfidence, 0)
        XCTAssertEqual(session.flashcards.count, 3)
        XCTAssertEqual(session.totalAnswers, 3)
        XCTAssertEqual(session.correctAnswers, 2)

        // An empty quiz response also surfaces a clear error.
        harness.store.errorMessage = nil
        harness.fake.handler = { _ in TestStreams.fragments(["   \n"]) }

        harness.store.ask()

        await waitUntil("empty quiz error") {
            !harness.store.isThinking
                && harness.store.errorMessage != nil
        }

        XCTAssertEqual(
            harness.store.errorMessage,
            AIError.emptyResponse.errorDescription
        )
        XCTAssertNil(harness.store.question)
        XCTAssertEqual(session.flashcards.count, 3)
    }

    func testFinishCancelsInFlightRequestAndIgnoresLateQuizResult() async throws {
        let harness = try makeStoreHarness()
        try await startSession(harness)

        harness.store.switchMode(.quiz)

        let gate = StreamGate()
        harness.fake.handler = { _ in gate.stream }

        harness.store.ask()

        await waitUntil("quiz request started") {
            harness.fake.requests.count == 1
                && harness.store.isThinking
        }

        let sessionID = try XCTUnwrap(harness.store.session?.id)

        harness.store.finishSession(
            completed: false,
            focused: 42,
            context: harness.context
        )

        XCTAssertNil(harness.store.session)
        XCTAssertFalse(harness.store.isThinking)
        XCTAssertNil(harness.store.activeRequestMode)

        let summary = try XCTUnwrap(harness.store.summary)

        XCTAssertEqual(summary.id, sessionID)
        XCTAssertFalse(summary.completed)
        XCTAssertEqual(summary.focusedSeconds, 42)
        XCTAssertNotNil(summary.endedAt)
        XCTAssertTrue(harness.store.summarySaved)
        XCTAssertNil(harness.store.summarySaveError)

        let lateJSON = quizJSON(
            question: "Late question",
            options: ["A", "B", "C", "D"],
            correctIndex: 0,
            explanation: "Late explanation.",
            concept: "Late"
        )

        gate.yield(lateJSON)
        gate.finish()

        try? await Task.sleep(nanoseconds: 80_000_000)

        XCTAssertNil(harness.store.session)
        XCTAssertNil(harness.store.question)
        XCTAssertNil(harness.store.selectedAnswer)
        XCTAssertTrue(summary.flashcards.isEmpty)
        XCTAssertNil(harness.store.errorMessage)

        // No active session after finishing.
        harness.store.ask()
        XCTAssertEqual(
            harness.store.errorMessage,
            "Start a focus session before asking the tutor."
        )
        XCTAssertEqual(harness.fake.requests.count, 1)
    }

    // MARK: - Workspace shortcuts

    func testWorkspaceShortcutsRequireActiveLockedSession() async throws {
        let harness = try makeStoreHarness()

        XCTAssertFalse(harness.store.handleWorkspaceShortcut(.selectMode(.quiz)))
        XCTAssertFalse(harness.store.handleWorkspaceShortcut(.toggleScratchpad))
        XCTAssertFalse(harness.store.handleWorkspaceShortcut(.pasteImage))
        XCTAssertFalse(harness.store.handleWorkspaceShortcut(.explainSelection))
        XCTAssertEqual(harness.store.mode, .grade)
        XCTAssertFalse(harness.store.showScratchpad)

        try await startSession(harness)

        // The injected presenter never activates the real window lock, so
        // shortcuts remain inactive here. Real window-lock behavior is
        // exercised outside the unit test host.
        XCTAssertFalse(harness.store.lock.isActive)
        XCTAssertFalse(harness.store.handleWorkspaceShortcut(.selectMode(.quiz)))
        XCTAssertFalse(harness.store.handleWorkspaceShortcut(.toggleScratchpad))
        XCTAssertEqual(harness.store.mode, .grade)
        XCTAssertFalse(harness.store.showScratchpad)
    }
}
