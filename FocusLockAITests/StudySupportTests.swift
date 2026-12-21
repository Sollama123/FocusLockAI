import XCTest
import SwiftUI
import AppKit
@testable import FocusLockAI

@MainActor
final class StudySupportTests: XCTestCase {
    // MARK: - Reference snapshot

    func testReferenceSnapshotSummarizesLibraryAndSkipsBlankPastedNotes() {
        let snapshot = StudyReferenceSnapshot(
            documents: [
                StudyReferenceDocument(
                    id: 1,
                    title: "Biology",
                    characterCount: 13
                ),
                StudyReferenceDocument(
                    id: 2,
                    title: "Chemistry",
                    characterCount: 11
                )
            ],
            pastedNotes: "  \n\t "
        )

        XCTAssertEqual(snapshot.characterCount, 24)
        XCTAssertTrue(snapshot.hasContent)
        XCTAssertNil(snapshot.validationError)
        XCTAssertEqual(snapshot.sections.map(\.title), ["Study Library"])
        XCTAssertEqual(snapshot.sessionNotes, snapshot.sections)
        XCTAssertTrue(
            snapshot.sections[0].content.contains("- Biology")
        )
        XCTAssertTrue(
            snapshot.sections[0].content.contains("- Chemistry")
        )
        XCTAssertTrue(
            snapshot.sections[0].content.contains("tutor retrieves relevant excerpts")
        )
        XCTAssertEqual(
            snapshot.documentIDs,
            [1, 2]
        )
        XCTAssertTrue(snapshot.personalChunks.isEmpty)
        XCTAssertFalse(snapshot.text.contains("# Biology"))
    }

    func testReferenceSnapshotIncludesPastedNotesAsSectionAndChunks() {
        let snapshot = StudyReferenceSnapshot(
            documents: [],
            pastedNotes: "My own notes."
        )

        XCTAssertEqual(
            snapshot.sections,
            [
                StudyMaterialSection(
                    title: "Personal Notes",
                    content: "My own notes."
                )
            ]
        )
        XCTAssertEqual(
            snapshot.sessionNotes,
            snapshot.sections
        )
        XCTAssertEqual(
            snapshot.text,
            "# Personal Notes\n\nMy own notes."
        )
        XCTAssertEqual(snapshot.characterCount, "My own notes.".count)
        XCTAssertTrue(snapshot.hasContent)
        XCTAssertEqual(snapshot.personalChunks.count, 1)
        XCTAssertEqual(snapshot.personalChunks[0].text, "My own notes.")

        let excerpts = snapshot.personalExcerpts(
            query: "What do my own notes say?"
        )
        XCTAssertEqual(excerpts.count, 1)
        XCTAssertEqual(excerpts[0].title, "Personal Notes")
        XCTAssertEqual(excerpts[0].text, "My own notes.")
    }

    func testReferenceSnapshotRejectsEmptyMaterials() {
        let snapshot = StudyReferenceSnapshot(
            documents: [],
            pastedNotes: " \n "
        )

        XCTAssertFalse(snapshot.hasContent)
        XCTAssertTrue(snapshot.sections.isEmpty)
        XCTAssertTrue(snapshot.text.isEmpty)
        XCTAssertEqual(
            snapshot.validationError,
            "Add study materials first."
        )
        XCTAssertTrue(snapshot.personalChunks.isEmpty)
    }

    func testReferenceSnapshotHasNoLegacyCharacterLimit() {
        let notes = String(repeating: "a", count: 120_000)
        let snapshot = StudyReferenceSnapshot(
            documents: [],
            pastedNotes: notes
        )

        XCTAssertTrue(snapshot.hasContent)
        XCTAssertNil(snapshot.validationError)
        XCTAssertEqual(snapshot.characterCount, 120_000)
        XCTAssertGreaterThan(snapshot.personalChunks.count, 1)
        XCTAssertFalse(snapshot.personalChunks.contains {
            $0.text.count > DocumentChunker.maximumChunkCharacters
        })
    }

    // MARK: - Ordering & analytics

    func testStudyOrderingIsDeterministicWithTieBreakers() {
        let first = StudyNote(title: "First", content: "1")
        first.createdAt = Date(timeIntervalSince1970: 100)
        first.id = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

        let tiedLaterID = StudyNote(title: "Tied B", content: "B")
        tiedLaterID.createdAt = Date(timeIntervalSince1970: 200)
        tiedLaterID.id = UUID(uuidString: "00000000-0000-0000-0000-0000000000B2")!

        let tiedEarlierID = StudyNote(title: "Tied A", content: "A")
        tiedEarlierID.createdAt = Date(timeIntervalSince1970: 200)
        tiedEarlierID.id = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!

        let ordered = StudyOrdering.notes([tiedLaterID, first, tiedEarlierID])

        XCTAssertEqual(ordered.map(\.title), ["First", "Tied A", "Tied B"])

        let card1 = Flashcard(front: "Q1", back: "A1", concept: "One", answeredCorrectly: true)
        card1.createdAt = Date(timeIntervalSince1970: 10)
        let card2 = Flashcard(front: "Q2", back: "A2", concept: "Two", answeredCorrectly: true)
        card2.createdAt = Date(timeIntervalSince1970: 20)
        let card3 = Flashcard(front: "Q3", back: "A3", concept: "Three", answeredCorrectly: true)
        card3.createdAt = Date(timeIntervalSince1970: 30)

        let cards = StudyOrdering.flashcards([card3, card1, card2])

        XCTAssertEqual(cards.map(\.front), ["Q1", "Q2", "Q3"])
        XCTAssertEqual(
            StudyOrdering.recentFlashcards(from: [card3, card1, card2], limit: 2).map(\.front),
            ["Q2", "Q3"]
        )
        XCTAssertTrue(
            StudyOrdering.recentFlashcards(from: [card1, card2], limit: 0).isEmpty
        )

        let submission1 = WorkSubmission(imageData: nil, feedback: "First")
        submission1.submittedAt = Date(timeIntervalSince1970: 50)
        let submission2 = WorkSubmission(imageData: nil, feedback: "Second")
        submission2.submittedAt = Date(timeIntervalSince1970: 40)

        XCTAssertEqual(
            StudyOrdering.submissions([submission1, submission2]).map(\.feedback),
            ["Second", "First"]
        )
    }

    func testConfidentConceptsRequireCorrectAndConfidentAndDeduplicate() {
        let first = flashcard(
            concept: "  Cell Division  ",
            correct: true,
            confidence: 3,
            createdAt: 1
        )
        let duplicate = flashcard(
            concept: "cell   division",
            correct: true,
            confidence: 3,
            createdAt: 2
        )
        let wrongButConfident = flashcard(
            concept: "Mitosis",
            correct: false,
            confidence: 3,
            createdAt: 3
        )
        let correctUnsure = flashcard(
            concept: "Photosynthesis",
            correct: true,
            confidence: 2,
            createdAt: 4
        )
        let correctConfident = flashcard(
            concept: "Zebra",
            correct: true,
            confidence: 3,
            createdAt: 5
        )
        let blank = flashcard(
            concept: "   ",
            correct: true,
            confidence: 3,
            createdAt: 6
        )

        let concepts = StudyAnalytics.confidentConcepts(
            from: [
                correctConfident,
                correctUnsure,
                wrongButConfident,
                duplicate,
                blank,
                first
            ]
        )

        XCTAssertEqual(concepts, ["Cell Division", "Zebra"])
    }

    func testStreakCountsConsecutiveDaysEndingTodayOrYesterday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let now = date(2026, 12, 18, hour: 12, calendar: calendar)
        let today = date(2026, 12, 18, hour: 8, calendar: calendar)
        let yesterday = date(2026, 12, 17, hour: 23, calendar: calendar)
        let twoDaysAgo = date(2026, 12, 16, hour: 1, calendar: calendar)
        let fourDaysAgo = date(2026, 12, 14, hour: 9, calendar: calendar)

        XCTAssertEqual(
            StudyAnalytics.streak(
                completedDates: [today, yesterday, twoDaysAgo, fourDaysAgo, today],
                calendar: calendar,
                now: now
            ),
            3
        )

        XCTAssertEqual(
            StudyAnalytics.streak(
                completedDates: [yesterday, twoDaysAgo],
                calendar: calendar,
                now: now
            ),
            2
        )

        XCTAssertEqual(
            StudyAnalytics.streak(
                completedDates: [today, twoDaysAgo],
                calendar: calendar,
                now: now
            ),
            1
        )

        XCTAssertEqual(
            StudyAnalytics.streak(
                completedDates: [],
                calendar: calendar,
                now: now
            ),
            0
        )

        let tomorrow = date(2026, 12, 19, hour: 9, calendar: calendar)

        XCTAssertEqual(
            StudyAnalytics.streak(
                completedDates: [tomorrow],
                calendar: calendar,
                now: now
            ),
            0
        )
    }

    func testTotalFocusedSecondsClampsNegativeValues() {
        let first = StudySession(plannedSeconds: 600, provider: "Ollama", model: "llava")
        first.focusedSeconds = 120
        let second = StudySession(plannedSeconds: 600, provider: "Ollama", model: "llava")
        second.focusedSeconds = -25
        let third = StudySession(plannedSeconds: 600, provider: "Ollama", model: "llava")
        third.focusedSeconds = 30

        XCTAssertEqual(
            StudyAnalytics.totalFocusedSeconds(sessions: [first, second, third]),
            150
        )
        XCTAssertEqual(StudyAnalytics.totalFocusedSeconds(sessions: []), 0)
    }

    func testUsageEstimatorLabels() {
        XCTAssertEqual(
            UsageEstimator.label(inputTokens: 100, outputTokens: 50, provider: .openAI),
            "~100 in / ~50 out tokens"
        )
        XCTAssertEqual(
            UsageEstimator.label(inputTokens: 0, outputTokens: 0, provider: .anthropic),
            "No token estimate yet"
        )
        XCTAssertEqual(
            UsageEstimator.label(inputTokens: -4, outputTokens: 7, provider: .gemini),
            "~0 in / ~7 out tokens"
        )
        XCTAssertEqual(
            UsageEstimator.label(inputTokens: 12, outputTokens: 3, provider: .ollama),
            "~15 tokens · Ollama (localhost)"
        )
        XCTAssertEqual(
            UsageEstimator.label(inputTokens: 0, outputTokens: 0, provider: .ollama),
            "~0 tokens · Ollama (localhost)"
        )
    }

    // MARK: - Quiz decoding

    func testQuizDecoderAcceptsPlainAndFencedJSON() throws {
        let json = """
        {
          "question": "  What is 2 + 2?  ",
          "options": ["3", " 4 ", "5", "6"],
          "correctIndex": 1,
          "explanation": "  Two plus two equals four.  ",
          "concept": "  Addition  "
        }
        """

        let plain = try QuizDecoder.decode(json)
        XCTAssertEqual(plain.question, "What is 2 + 2?")
        XCTAssertEqual(plain.options, ["3", "4", "5", "6"])
        XCTAssertEqual(plain.correctIndex, 1)
        XCTAssertEqual(plain.explanation, "Two plus two equals four.")
        XCTAssertEqual(plain.concept, "Addition")
        XCTAssertEqual(plain.id, "What is 2 + 2?")

        let fenced = try QuizDecoder.decode("```json\n\(json)\n```")
        XCTAssertEqual(fenced, plain)

        let fencedNoLanguage = try QuizDecoder.decode("```\n\(json)\n```")
        XCTAssertEqual(fencedNoLanguage, plain)
    }

    func testQuizDecoderRejectsInvalidPayloads() {
        func assertError(
            _ text: String,
            _ expected: QuizDecodingError,
            file: StaticString = #filePath,
            line: UInt = #line
        ) {
            do {
                _ = try QuizDecoder.decode(text)
                XCTFail("Expected \(expected), but decode succeeded", file: file, line: line)
            } catch let error as QuizDecodingError {
                XCTAssertEqual(error, expected, file: file, line: line)
                XCTAssertFalse(error.localizedDescription.isEmpty, file: file, line: line)
            } catch {
                XCTFail("Unexpected error: \(error)", file: file, line: line)
            }
        }

        func json(
            question: String = "\"Q?\"",
            options: String = "[\"A\",\"B\",\"C\",\"D\"]",
            correctIndex: String = "0",
            explanation: String = "\"Because.\"",
            concept: String = "\"Topic\""
        ) -> String {
            """
            {"question":\(question),"options":\(options),"correctIndex":\(correctIndex),"explanation":\(explanation),"concept":\(concept)}
            """
        }

        assertError("", .malformed)
        assertError("   ", .malformed)
        assertError("not json", .malformed)
        assertError("Here is the quiz: \(json())", .malformed)
        assertError("```json\n\(json())\n``` trailing", .malformed)
        assertError("```json\n\n```", .malformed)
        assertError(json(question: "\"   \""), .emptyQuestion)
        assertError(json(options: "[\"A\",\"B\",\"C\"]"), .invalidOptionCount)
        assertError(json(options: "[\"A\",\"B\",\"C\",\"D\",\"E\"]"), .invalidOptionCount)
        assertError(json(options: "[\"A\",\" \",\"C\",\"D\"]"), .emptyOption)
        assertError(json(options: "[\"A\",\" a \",\"C\",\"D\"]"), .duplicateOptions)
        assertError(json(correctIndex: "4"), .invalidCorrectIndex)
        assertError(json(correctIndex: "-1"), .invalidCorrectIndex)
        assertError(json(correctIndex: "\"1\""), .malformed)
        assertError(json(explanation: "\"  \""), .emptyExplanation)
        assertError(json(concept: "\" \\n \""), .emptyConcept)
        assertError(
            "{\"question\":\"Q?\",\"options\":[\"A\",\"B\",\"C\",\"D\"],\"correctIndex\":0,\"explanation\":\"Because.\"}",
            .malformed
        )
        assertError(
            String(repeating: " ", count: QuizDecoder.maximumResponseBytes + 1),
            .tooLarge
        )
    }

    // MARK: - Exports

    func testMarkdownExportIncludesSessionContentInStableOrder() {
        let session = StudySession(plannedSeconds: 1_500, provider: "OpenAI", model: "gpt-4o")
        session.startedAt = Date(timeIntervalSince1970: 1_800_000_000)
        session.focusedSeconds = 750
        session.completed = false
        session.correctAnswers = 1
        session.totalAnswers = 2
        session.scratchpad = "Remember to review chapter 3."

        let laterNote = StudyNote(title: "Later", content: "Second note body")
        laterNote.createdAt = Date(timeIntervalSince1970: 200)
        let earlierNote = StudyNote(title: "Earlier", content: "First note body")
        earlierNote.createdAt = Date(timeIntervalSince1970: 100)
        session.notes = [laterNote, earlierNote]

        let submission = WorkSubmission(imageData: nil, feedback: "**Well done**")
        submission.submittedAt = Date(timeIntervalSince1970: 300)
        session.submissions = [submission]

        let laterCard = Flashcard(
            front: "Later front",
            back: "Later back",
            concept: "Later Concept",
            answeredCorrectly: true
        )
        laterCard.createdAt = Date(timeIntervalSince1970: 200)
        let earlierCard = Flashcard(
            front: "Earlier front",
            back: "Earlier back",
            concept: "Earlier Concept",
            answeredCorrectly: false
        )
        earlierCard.createdAt = Date(timeIntervalSince1970: 100)
        session.flashcards = [laterCard, earlierCard]

        let markdown = StudyExport.markdown(for: session)

        XCTAssertTrue(markdown.contains("# FocusLock Study Session"))
        XCTAssertTrue(markdown.contains("Focused: 12 minutes"))
        XCTAssertTrue(markdown.contains("Completed: No"))
        XCTAssertTrue(markdown.contains("Quiz accuracy: 1/2"))
        XCTAssertTrue(markdown.contains("Remember to review chapter 3."))
        XCTAssertTrue(markdown.contains("## Earlier\n\nFirst note body"))
        XCTAssertTrue(markdown.contains("## Later\n\nSecond note body"))
        XCTAssertTrue(markdown.contains("## Work feedback\n\n**Well done**"))
        XCTAssertTrue(markdown.contains("## Earlier Concept"))
        XCTAssertTrue(markdown.contains("## Later Concept"))
        XCTAssertTrue(markdown.contains("**Question:** Earlier front"))
        XCTAssertTrue(markdown.contains("**Answer:** Later back"))

        let earlierRange = markdown.range(of: "## Earlier\n")
        let laterRange = markdown.range(of: "## Later\n")
        XCTAssertNotNil(earlierRange)
        XCTAssertNotNil(laterRange)
        if let earlierRange, let laterRange {
            XCTAssertLessThan(earlierRange.lowerBound, laterRange.lowerBound)
        }
    }

    func testAnkiCSVQuotesFieldsAndKeepsStableOrder() {
        let session = StudySession(plannedSeconds: 1_500, provider: "Ollama", model: "llava")

        let first = Flashcard(
            front: "Say \"hello\"",
            back: "Line one\nLine two",
            concept: "Greeting",
            answeredCorrectly: true
        )
        first.createdAt = Date(timeIntervalSince1970: 10)

        let second = Flashcard(
            front: "Comma, question?",
            back: "Answer, with comma",
            concept: "Punctuation",
            answeredCorrectly: false
        )
        second.createdAt = Date(timeIntervalSince1970: 20)

        session.flashcards = [second, first]

        let csv = StudyExport.ankiCSV(for: session)

        XCTAssertEqual(
            csv,
            "\"Say \"\"hello\"\"\",\"Line one\nLine two\"\r\n\"Comma, question?\",\"Answer, with comma\""
        )
        XCTAssertEqual(StudyExport.csvField("a\"b"), "\"a\"\"b\"")
        XCTAssertEqual(StudyExport.csvField(""), "\"\"")

        let empty = StudySession(plannedSeconds: 1, provider: "Ollama", model: "llava")
        XCTAssertEqual(StudyExport.ankiCSV(for: empty), "")
    }

    // MARK: - Recovery

    func testInterruptedSessionsExcludeEndedAndSortNewestFirst() {
        let oldest = StudySession(plannedSeconds: 60, provider: "Ollama", model: "llava")
        oldest.startedAt = Date(timeIntervalSince1970: 100)
        oldest.id = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

        let newest = StudySession(plannedSeconds: 60, provider: "Ollama", model: "llava")
        newest.startedAt = Date(timeIntervalSince1970: 300)
        newest.id = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!

        let tiedLower = StudySession(plannedSeconds: 60, provider: "Ollama", model: "llava")
        tiedLower.startedAt = Date(timeIntervalSince1970: 200)
        tiedLower.id = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!

        let tiedHigher = StudySession(plannedSeconds: 60, provider: "Ollama", model: "llava")
        tiedHigher.startedAt = Date(timeIntervalSince1970: 200)
        tiedHigher.id = UUID(uuidString: "00000000-0000-0000-0000-0000000000B2")!

        let finished = StudySession(plannedSeconds: 60, provider: "Ollama", model: "llava")
        finished.startedAt = Date(timeIntervalSince1970: 400)
        finished.endedAt = Date(timeIntervalSince1970: 460)

        let interrupted = StudyRecovery.interruptedSessions(
            from: [oldest, finished, tiedLower, newest, tiedHigher]
        )

        XCTAssertEqual(
            interrupted.map(\.id),
            [newest.id, tiedHigher.id, tiedLower.id, oldest.id]
        )
        XCTAssertEqual(
            StudyRecovery.interruptedSessions(from: [finished]),
            []
        )
    }

    // MARK: - Markdown blocks

    func testMarkdownBlockParserHandlesNativeBlocks() {
        let source = """
        # Title

        Intro line one
        intro line two

        - bullet one
        * bullet two
        + bullet three

        1. first item
        2) second item

        ```swift
        let answer = 42
        print(answer)
        ```

        ### Third level
        ##NotAHeading
        ####### Seven hashes
        """

        let blocks = MarkdownBlockParser.parse(source)

        XCTAssertEqual(
            blocks,
            [
                .heading(level: 1, text: "Title"),
                .paragraph("Intro line one\nintro line two"),
                .bullets(["bullet one", "bullet two", "bullet three"]),
                .numbered(["first item", "second item"]),
                .codeBlock("let answer = 42\nprint(answer)"),
                .heading(level: 3, text: "Third level"),
                .paragraph("##NotAHeading\n####### Seven hashes")
            ]
        )
    }

    func testMarkdownBlockParserNormalizesLineEndingsAndUnclosedFence() {
        let blocks = MarkdownBlockParser.parse(
            "## Heading\r\n\r\nParagraph\r\n\r\n```\r\ncode line 1\r\ncode line 2"
        )

        XCTAssertEqual(
            blocks,
            [
                .heading(level: 2, text: "Heading"),
                .paragraph("Paragraph"),
                .codeBlock("code line 1\ncode line 2")
            ]
        )
    }

    func testMarkdownBlockParserEdgeCases() {
        XCTAssertEqual(MarkdownBlockParser.parse(""), [])
        XCTAssertEqual(MarkdownBlockParser.parse("   \n\n  "), [])
        XCTAssertEqual(
            MarkdownBlockParser.parse("```\ncode only\n```"),
            [.codeBlock("code only")]
        )
        XCTAssertEqual(
            MarkdownBlockParser.parse("- \n1. \nPlain"),
            [.paragraph("-\n1.\nPlain")]
        )
        XCTAssertEqual(
            MarkdownBlockParser.parse("Paragraph\n# Heading\nNext paragraph"),
            [
                .paragraph("Paragraph"),
                .heading(level: 1, text: "Heading"),
                .paragraph("Next paragraph")
            ]
        )
    }

    // MARK: - Helpers

    private func flashcard(
        concept: String,
        correct: Bool,
        confidence: Int,
        createdAt: TimeInterval
    ) -> Flashcard {
        let card = Flashcard(
            front: "Question",
            back: "Answer",
            concept: concept,
            answeredCorrectly: correct
        )
        card.confidence = confidence
        card.createdAt = Date(timeIntervalSince1970: createdAt)
        return card
    }

    private func date(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        hour: Int,
        calendar: Calendar
    ) -> Date {
        calendar.date(
            from: DateComponents(
                year: year,
                month: month,
                day: day,
                hour: hour
            )
        )!
    }
}

@MainActor
final class SetupRenderingTests: XCTestCase {
    private func render(_ scheme: NSAppearance.Name) throws -> (mean: Double, png: Data) {
        let container = try makeTestContainer()
        let view = SetupView(store: makeTestStore())
            .modelContainer(container)
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: scheme)
        host.frame = NSRect(x: 0, y: 0, width: 1_080, height: 820)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        host.layoutSubtreeIfNeeded()

        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)

        var sum = 0.0
        var count = 0.0
        for y in stride(from: 0, to: rep.pixelsHigh, by: 8) {
            for x in stride(from: 0, to: rep.pixelsWide, by: 8) {
                if let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) {
                    sum += Double(c.redComponent + c.greenComponent + c.blueComponent) / 3
                    count += 1
                }
            }
        }
        return (sum / max(count, 1), try XCTUnwrap(rep.representation(using: .png, properties: [:])))
    }

    func testSetupScreenRendersInLightAndDark() throws {
        let light = try render(.aqua)
        let dark = try render(.darkAqua)

        XCTAssertGreaterThan(light.mean, 0.6, "light appearance should render a light canvas")
        XCTAssertLessThan(dark.mean, 0.25, "dark appearance should render a dark canvas")

        if let dir = ProcessInfo.processInfo.environment["FL_RENDER_DIR"] {
            try light.png.write(to: URL(fileURLWithPath: dir + "/setup-light.png"))
            try dark.png.write(to: URL(fileURLWithPath: dir + "/setup-dark.png"))
        }
    }
}
