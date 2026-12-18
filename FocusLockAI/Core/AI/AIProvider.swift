import Foundation

enum AIProvider: String, CaseIterable, Identifiable {
    case openAI = "OpenAI"
    case anthropic = "Anthropic"
    case gemini = "Google Gemini"
    case ollama = "Ollama"

    var id: String {
        rawValue
    }

    var keychainAccount: String {
        switch self {
        case .openAI:
            return "openai"

        case .anthropic:
            return "anthropic"

        case .gemini:
            return "gemini"

        case .ollama:
            return "ollama"
        }
    }

    var defaultModel: String {
        switch self {
        case .openAI:
            return "gpt-4o"

        case .anthropic:
            return "claude-3-5-sonnet-latest"

        case .gemini:
            return "gemini-2.5-flash"

        case .ollama:
            return "llava"
        }
    }

    var requiresAPIKey: Bool {
        self != .ollama
    }

    var keyURL: URL? {
        switch self {
        case .openAI:
            return URL(
                string: "https://platform.openai.com/api-keys"
            )

        case .anthropic:
            return URL(
                string: "https://console.anthropic.com/settings/keys"
            )

        case .gemini:
            return URL(
                string: "https://aistudio.google.com/apikey"
            )

        case .ollama:
            return URL(
                string: "https://ollama.com"
            )
        }
    }
}

enum TutorMode: String, CaseIterable, Identifiable {
    case grade = "Check Work"
    case quiz = "Quiz Me"
    case explain = "Explain"
    case feynman = "Feynman"

    var id: String {
        rawValue
    }

    var icon: String {
        switch self {
        case .grade:
            return "checkmark.seal"

        case .quiz:
            return "rectangle.stack"

        case .explain:
            return "sparkles"

        case .feynman:
            return "brain.head.profile"
        }
    }

    var instructions: String {
        switch self {
        case .grade:
            return """
            You are a careful handwritten-work grader.

            Compare the submitted work with the reference notes.
            Identify the relevant visible steps.
            Distinguish correct reasoning from mistakes.

            Structure your response:

            ## Overall assessment
            ## Correct steps
            ## Fix these steps
            ## Your next hint

            Do not give away the completed solution unless
            the student explicitly requests it.

            Do not invent unreadable handwriting.
            State when an image is unclear.
            """

        case .quiz:
            return """
            Generate ONE multiple choice question based only
            on the supplied reference notes.

            Return only a valid JSON object in this format:

            {
              "question": "Question text",
              "options": ["A", "B", "C", "D"],
              "correctIndex": 0,
              "explanation": "Why this answer is correct",
              "concept": "Concept name"
            }

            correctIndex must be an integer from 0 through 3.
            Use four distinct options and exactly one correct answer.
            Do not include Markdown code fences.
            """

        case .explain:
            return """
            You are a patient study tutor.

            Explain concepts clearly using simple language,
            concrete analogies and structured examples.

            Use the provided reference notes as your source.
            Cite relevant numbered pages as [Page X].

            Explicitly identify information that cannot
            be established from the notes.
            """

        case .feynman:
            return """
            The student is attempting to explain a topic
            from memory using the Feynman technique.

            Evaluate their explanation against the notes.

            Use this structure:

            ## Score: X/100
            ## What you understand
            ## Missing concepts
            ## Misconceptions
            ## Try explaining this next

            Reward accurate, clear understanding rather
            than memorized phrasing.
            """
        }
    }
}

struct StudyQuestion: Codable, Identifiable {
    var id: String {
        question
    }

    let question: String
    let options: [String]
    let correctIndex: Int
    let explanation: String
    let concept: String
}
