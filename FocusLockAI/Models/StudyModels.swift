import Foundation
import SwiftData

@Model
final class StudySession {
    @Attribute(.unique)
    var id: UUID

    var startedAt: Date
    var endedAt: Date?

    var plannedSeconds: Int
    var focusedSeconds: Int

    var provider: String
    var model: String

    var completed: Bool

    var correctAnswers: Int
    var totalAnswers: Int

    var scratchpad: String

    @Relationship(deleteRule: .cascade)
    var notes: [StudyNote] = []

    @Relationship(deleteRule: .cascade)
    var flashcards: [Flashcard] = []

    @Relationship(deleteRule: .cascade)
    var submissions: [WorkSubmission] = []

    init(
        plannedSeconds: Int,
        provider: String,
        model: String
    ) {
        id = UUID()
        startedAt = Date()

        self.plannedSeconds = plannedSeconds
        focusedSeconds = 0

        self.provider = provider
        self.model = model

        completed = false

        correctAnswers = 0
        totalAnswers = 0

        scratchpad = ""
    }

    var accuracy: Double {
        guard totalAnswers > 0 else {
            return 0
        }

        return Double(correctAnswers)
            / Double(totalAnswers)
    }
}

@Model
final class StudyNote {
    @Attribute(.unique)
    var id: UUID

    var title: String
    var content: String
    var createdAt: Date

    init(title: String, content: String) {
        id = UUID()
        self.title = title
        self.content = content
        createdAt = Date()
    }
}

@Model
final class Flashcard {
    @Attribute(.unique)
    var id: UUID

    var front: String
    var back: String
    var concept: String

    var confidence: Int
    var answeredCorrectly: Bool

    var createdAt: Date

    init(
        front: String,
        back: String,
        concept: String,
        answeredCorrectly: Bool
    ) {
        id = UUID()

        self.front = front
        self.back = back
        self.concept = concept

        self.answeredCorrectly = answeredCorrectly
        confidence = 0
        createdAt = Date()
    }
}

@Model
final class WorkSubmission {
    @Attribute(.unique)
    var id: UUID

    var submittedAt: Date
    var feedback: String

    @Attribute(.externalStorage)
    var imageData: Data?

    init(
        imageData: Data?,
        feedback: String
    ) {
        id = UUID()
        submittedAt = Date()

        self.imageData = imageData
        self.feedback = feedback
    }
}
