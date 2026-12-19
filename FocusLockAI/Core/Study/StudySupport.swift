import Foundation
import SwiftData

struct StudyMaterialSection: Equatable, Sendable {
    let title: String
    let content: String
}

struct StudyReferenceDocument: Equatable, Sendable {
    let id: Int64
    let title: String
    let characterCount: Int

    init(
        id: Int64,
        title: String,
        characterCount: Int
    ) {
        self.id = id
        self.title = title
        self.characterCount = characterCount
    }

    init(
        libraryDocument: LibraryDocument
    ) {
        id = libraryDocument.id
        title = libraryDocument.title
        characterCount = libraryDocument.characterCount
    }
}

struct StudyReferenceSnapshot: Equatable, Sendable {
    let documents: [StudyReferenceDocument]
    let pastedNotes: String
    let personalChunks: [PersonalNoteChunk]

    init(
        documents: [StudyReferenceDocument],
        pastedNotes: String
    ) {
        self.documents = documents
        let trimmedNotes = pastedNotes.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        self.pastedNotes = trimmedNotes
        personalChunks = PersonalNoteRetrieval.chunks(
            from: trimmedNotes
        )
    }

    var characterCount: Int {
        documents.reduce(0) {
            $0 + $1.characterCount
        } + pastedNotes.count
    }

    var hasContent: Bool {
        !documents.isEmpty
            || !pastedNotes.trimmingCharacters(
                in: .whitespacesAndNewlines
            ).isEmpty
    }

    var validationError: String? {
        hasContent ? nil : "Add study materials first."
    }

    var documentIDs: Set<Int64> {
        Set(documents.map(\.id))
    }

    var sections: [StudyMaterialSection] {
        var result: [StudyMaterialSection] = []

        if !documents.isEmpty {
            var titleLines = documents.prefix(200).map {
                "- \($0.title)"
            }

            if documents.count > 200 {
                titleLines.append(
                    "- … and \(documents.count - 200) more"
                )
            }

            let titles = titleLines.joined(separator: "\n")
            let noun = documents.count == 1
                ? "document"
                : "documents"

            result.append(
                StudyMaterialSection(
                    title: "Study Library",
                    content: """
                    \(documents.count) \(noun) saved. The tutor retrieves relevant excerpts from these files.

                    \(titles)
                    """
                )
            )
        }

        if !pastedNotes.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty {
            result.append(
                StudyMaterialSection(
                    title: "Personal Notes",
                    content: pastedNotes
                )
            )
        }

        return result
    }

    var sessionNotes: [StudyMaterialSection] {
        sections
    }

    var text: String {
        sections.map {
            "# \($0.title)\n\n\($0.content)"
        }
        .joined(separator: "\n\n---\n\n")
    }

    func personalExcerpts(
        query: String,
        limit: Int = 2,
        maxCharacters: Int = 3_500
    ) -> [StudyExcerpt] {
        PersonalNoteRetrieval.excerpts(
            from: personalChunks,
            query: query,
            limit: limit,
            maxCharacters: maxCharacters
        )
    }
}

enum StudyOrdering {
    static func notes(_ notes: [StudyNote]) -> [StudyNote] {
        notes.sorted {
            if $0.createdAt != $1.createdAt {
                return $0.createdAt < $1.createdAt
            }

            return $0.id.uuidString < $1.id.uuidString
        }
    }

    static func flashcards(_ cards: [Flashcard]) -> [Flashcard] {
        cards.sorted {
            if $0.createdAt != $1.createdAt {
                return $0.createdAt < $1.createdAt
            }

            return $0.id.uuidString < $1.id.uuidString
        }
    }

    static func submissions(
        _ submissions: [WorkSubmission]
    ) -> [WorkSubmission] {
        submissions.sorted {
            if $0.submittedAt != $1.submittedAt {
                return $0.submittedAt < $1.submittedAt
            }

            return $0.id.uuidString < $1.id.uuidString
        }
    }

    static func recentFlashcards(
        from cards: [Flashcard],
        limit: Int = 5
    ) -> [Flashcard] {
        guard limit > 0 else {
            return []
        }

        return Array(flashcards(cards).suffix(limit))
    }
}

@MainActor
enum StudyAnalytics {
    static func confidentConcepts(
        from flashcards: [Flashcard]
    ) -> [String] {
        var seen = Set<String>()
        var concepts: [String] = []

        for card in StudyOrdering.flashcards(flashcards) {
            guard card.answeredCorrectly, card.confidence == 3 else {
                continue
            }

            let display = card.concept.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            guard !display.isEmpty else {
                continue
            }

            let key = normalizedConcept(display)

            if seen.insert(key).inserted {
                concepts.append(display)
            }
        }

        return concepts.sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    static func streak(
        completedDates: [Date],
        calendar: Calendar = .current,
        now: Date = Date()
    ) -> Int {
        let completedDays = Set(
            completedDates.map { calendar.startOfDay(for: $0) }
        )

        guard !completedDays.isEmpty else {
            return 0
        }

        var cursor = calendar.startOfDay(for: now)

        if !completedDays.contains(cursor) {
            guard let yesterday = calendar.date(
                byAdding: .day,
                value: -1,
                to: cursor
            ) else {
                return 0
            }

            cursor = yesterday
        }

        var count = 0

        while completedDays.contains(cursor) {
            count += 1

            guard let previous = calendar.date(
                byAdding: .day,
                value: -1,
                to: cursor
            ) else {
                break
            }

            cursor = previous
        }

        return count
    }

    static func totalFocusedSeconds(
        sessions: [StudySession]
    ) -> Int {
        sessions.reduce(0) {
            $0 + max(0, $1.focusedSeconds)
        }
    }

    private static func normalizedConcept(
        _ concept: String
    ) -> String {
        concept.lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}

enum UsageEstimator {
    static func label(
        inputTokens: Int,
        outputTokens: Int,
        provider: AIProvider
    ) -> String {
        let input = max(0, inputTokens)
        let output = max(0, outputTokens)

        if provider == .ollama {
            return "~\(input + output) tokens · Ollama (localhost)"
        }

        guard input > 0 || output > 0 else {
            return "No token estimate yet"
        }

        return "~\(input) in / ~\(output) out tokens"
    }
}

enum QuizDecodingError: LocalizedError, Equatable {
    case tooLarge
    case malformed
    case emptyQuestion
    case invalidOptionCount
    case emptyOption
    case duplicateOptions
    case invalidCorrectIndex
    case emptyExplanation
    case emptyConcept

    var errorDescription: String? {
        switch self {
        case .tooLarge:
            return "The quiz response was too large to process."

        case .malformed:
            return "The quiz response was not valid JSON."

        case .emptyQuestion:
            return "The quiz response did not include a question."

        case .invalidOptionCount:
            return "The quiz must contain exactly four options."

        case .emptyOption:
            return "Every quiz option must be non-empty."

        case .duplicateOptions:
            return "The quiz options must all be different."

        case .invalidCorrectIndex:
            return "The quiz answer index was invalid."

        case .emptyExplanation:
            return "The quiz response did not include an explanation."

        case .emptyConcept:
            return "The quiz response did not include a concept."
        }
    }
}

enum QuizDecoder {
    static let maximumResponseBytes = 32_768

    static func decode(
        _ text: String
    ) throws -> StudyQuestion {
        guard text.utf8.count <= maximumResponseBytes else {
            throw QuizDecodingError.tooLarge
        }

        let json = try extractJSON(from: text)
        let data = Data(json.utf8)

        let decoded: StudyQuestion

        do {
            decoded = try JSONDecoder().decode(
                StudyQuestion.self,
                from: data
            )
        } catch {
            throw QuizDecodingError.malformed
        }

        let question = decoded.question.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !question.isEmpty else {
            throw QuizDecodingError.emptyQuestion
        }

        guard decoded.options.count == 4 else {
            throw QuizDecodingError.invalidOptionCount
        }

        let options = decoded.options.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        guard options.allSatisfy({ !$0.isEmpty }) else {
            throw QuizDecodingError.emptyOption
        }

        let normalizedOptions = options.map {
            $0.lowercased()
                .split(whereSeparator: \.isWhitespace)
                .joined(separator: " ")
        }

        guard Set(normalizedOptions).count == 4 else {
            throw QuizDecodingError.duplicateOptions
        }

        guard (0..<4).contains(decoded.correctIndex) else {
            throw QuizDecodingError.invalidCorrectIndex
        }

        let explanation = decoded.explanation.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !explanation.isEmpty else {
            throw QuizDecodingError.emptyExplanation
        }

        let concept = decoded.concept.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !concept.isEmpty else {
            throw QuizDecodingError.emptyConcept
        }

        return StudyQuestion(
            question: question,
            options: options,
            correctIndex: decoded.correctIndex,
            explanation: explanation,
            concept: concept
        )
    }

    private static func extractJSON(
        from text: String
    ) throws -> String {
        let trimmed = text.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !trimmed.isEmpty else {
            throw QuizDecodingError.malformed
        }

        if trimmed.hasPrefix("```") {
            let pattern = "\\A```(?:json)?[ \\t]*\\r?\\n([\\s\\S]*?)\\r?\\n?```\\z"

            guard let regex = try? NSRegularExpression(
                pattern: pattern,
                options: [.caseInsensitive]
            ) else {
                throw QuizDecodingError.malformed
            }

            let range = NSRange(
                trimmed.startIndex..<trimmed.endIndex,
                in: trimmed
            )

            guard
                let match = regex.firstMatch(
                    in: trimmed,
                    options: [],
                    range: range
                ),
                match.numberOfRanges > 1,
                let innerRange = Range(
                    match.range(at: 1),
                    in: trimmed
                )
            else {
                throw QuizDecodingError.malformed
            }

            let inner = String(trimmed[innerRange]).trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            guard !inner.isEmpty else {
                throw QuizDecodingError.malformed
            }

            return inner
        }

        guard trimmed.hasPrefix("{"), trimmed.hasSuffix("}") else {
            throw QuizDecodingError.malformed
        }

        return trimmed
    }
}

@MainActor
enum StudyExport {
    static func markdown(
        for session: StudySession
    ) -> String {
        var result = """
        # FocusLock Study Session

        Date: \(session.startedAt.formatted())
        Focused: \(session.focusedSeconds / 60) minutes
        Completed: \(session.completed ? "Yes" : "No")
        Quiz accuracy: \(session.correctAnswers)/\(session.totalAnswers)

        ## Scratchpad

        \(session.scratchpad)


        """

        for note in StudyOrdering.notes(session.notes) {
            result += """


            ## \(note.title)

            \(note.content)

            """
        }

        for work in StudyOrdering.submissions(session.submissions) {
            result += """


            ## Work feedback

            \(work.feedback)

            """
        }

        for card in StudyOrdering.flashcards(session.flashcards) {
            result += """


            ## \(card.concept)

            **Question:** \(card.front)

            **Answer:** \(card.back)

            """
        }

        return result
    }

    static func ankiCSV(
        for session: StudySession
    ) -> String {
        StudyOrdering.flashcards(session.flashcards).map { card in
            "\(csvField(card.front)),\(csvField(card.back))"
        }
        .joined(separator: "\r\n")
    }

    static func csvField(
        _ string: String
    ) -> String {
        let escaped = string.replacingOccurrences(
            of: "\"",
            with: "\"\""
        )

        return "\"\(escaped)\""
    }
}

@MainActor
enum StudyRecovery {
    static func interruptedSessions(
        from sessions: [StudySession]
    ) -> [StudySession] {
        sessions
            .filter { $0.endedAt == nil }
            .sorted {
                if $0.startedAt != $1.startedAt {
                    return $0.startedAt > $1.startedAt
                }

                return $0.id.uuidString > $1.id.uuidString
            }
    }
}

enum MarkdownBlock: Equatable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case bullets([String])
    case numbered([String])
    case codeBlock(String)
}

enum MarkdownBlockParser {
    static func parse(
        _ source: String
    ) -> [MarkdownBlock] {
        let normalized = source
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let lines = normalized.components(separatedBy: "\n")

        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var index = 0

        func flushParagraph() {
            guard !paragraph.isEmpty else {
                return
            }

            blocks.append(
                .paragraph(paragraph.joined(separator: "\n"))
            )

            paragraph.removeAll()
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(
                in: .whitespaces
            )

            if trimmed.hasPrefix("```") {
                flushParagraph()
                index += 1

                var codeLines: [String] = []

                while index < lines.count,
                      !lines[index].trimmingCharacters(
                        in: .whitespaces
                      ).hasPrefix("```") {
                    codeLines.append(lines[index])
                    index += 1
                }

                if index < lines.count {
                    index += 1
                }

                blocks.append(
                    .codeBlock(codeLines.joined(separator: "\n"))
                )

                continue
            }

            if trimmed.isEmpty {
                flushParagraph()
                index += 1
                continue
            }

            if let heading = heading(from: line) {
                flushParagraph()
                blocks.append(heading)
                index += 1
                continue
            }

            if let firstBullet = bulletText(from: line) {
                flushParagraph()
                var items = [firstBullet]
                index += 1

                while index < lines.count,
                      let next = bulletText(from: lines[index]) {
                    items.append(next)
                    index += 1
                }

                blocks.append(.bullets(items))
                continue
            }

            if let firstNumber = numberedText(from: line) {
                flushParagraph()
                var items = [firstNumber]
                index += 1

                while index < lines.count,
                      let next = numberedText(from: lines[index]) {
                    items.append(next)
                    index += 1
                }

                blocks.append(.numbered(items))
                continue
            }

            paragraph.append(trimmed)
            index += 1
        }

        flushParagraph()

        return blocks
    }

    private static func heading(
        from line: String
    ) -> MarkdownBlock? {
        let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
        let hashes = trimmed.prefix(while: { $0 == "#" }).count

        guard hashes >= 1, hashes <= 6 else {
            return nil
        }

        let remainder = trimmed.dropFirst(hashes)

        guard remainder.first == " " else {
            return nil
        }

        let text = remainder.dropFirst().trimmingCharacters(
            in: .whitespaces
        )

        guard !text.isEmpty else {
            return nil
        }

        return .heading(level: hashes, text: text)
    }

    private static func bulletText(
        from line: String
    ) -> String? {
        let trimmed = line.trimmingCharacters(
            in: .whitespaces
        )

        guard trimmed.count >= 2 else {
            return nil
        }

        let marker = trimmed.first
        guard marker == "-" || marker == "*" || marker == "+" else {
            return nil
        }

        let remainder = trimmed.dropFirst()

        guard remainder.first == " " else {
            return nil
        }

        let text = remainder.dropFirst().trimmingCharacters(
            in: .whitespaces
        )

        return text.isEmpty ? nil : text
    }

    private static func numberedText(
        from line: String
    ) -> String? {
        let trimmed = line.trimmingCharacters(
            in: .whitespaces
        )
        let digits = trimmed.prefix(while: \.isNumber)

        guard !digits.isEmpty else {
            return nil
        }

        let afterDigits = trimmed.dropFirst(digits.count)

        guard
            let separator = afterDigits.first,
            separator == "." || separator == ")",
            afterDigits.dropFirst().first == " "
        else {
            return nil
        }

        let text = afterDigits.dropFirst(2).trimmingCharacters(
            in: .whitespaces
        )

        return text.isEmpty ? nil : text
    }
}
