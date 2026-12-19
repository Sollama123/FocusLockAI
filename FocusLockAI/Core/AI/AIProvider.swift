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

            Use the provided reference excerpts as your source.
            Cite sources inline using the supplied source labels,
            for example [Page 2] or [Slide 4].
            Do not invent citations.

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

struct StudyQuestion: Codable, Identifiable, Equatable {
    var id: String {
        question
    }

    let question: String
    let options: [String]
    let correctIndex: Int
    let explanation: String
    let concept: String
}

extension AIProvider {
    static let maximumModelIdentifierLength = 200

    static func normalizedModelIdentifier(
        _ raw: String
    ) -> String {
        raw.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }

    /// Shared validation used by Setup, Settings, session startup, and requests.
    static func modelIdentifierError(
        _ raw: String,
        for provider: AIProvider
    ) -> String? {
        let model = normalizedModelIdentifier(raw)

        guard !model.isEmpty else {
            return "Enter a non-empty model identifier."
        }

        guard model.count <= maximumModelIdentifierLength else {
            return "The model identifier is too long."
        }

        if model.unicodeScalars.contains(where: {
            CharacterSet.controlCharacters.contains($0)
        }) {
            return "The model identifier contains unsupported characters."
        }

        if model.contains("..") {
            return "The model identifier cannot contain '..'."
        }

        switch provider {
        case .ollama:
            if model.contains("//") || model.hasSuffix("/") {
                return "Enter a valid Ollama model name, such as llama3.2 or library/llava."
            }

            let allowed = #"^[A-Za-z0-9][A-Za-z0-9._:/\-]*$"#

            guard model.range(
                of: allowed,
                options: .regularExpression
            ) != nil else {
                return "Ollama model names may contain letters, numbers, '.', '_', ':', '-', and '/'."
            }

        case .openAI, .anthropic:
            let allowed = #"^[A-Za-z0-9][A-Za-z0-9._:\-]*$"#

            guard model.range(
                of: allowed,
                options: .regularExpression
            ) != nil else {
                return "The model identifier contains unsupported characters."
            }

        case .gemini:
            if model.contains("/") {
                return "Enter the bare Gemini model ID without a 'models/' prefix or path."
            }

            let allowed = #"^[A-Za-z0-9][A-Za-z0-9._:\-]*$"#

            guard model.range(
                of: allowed,
                options: .regularExpression
            ) != nil else {
                return "The model identifier contains unsupported characters."
            }
        }

        return nil
    }

    func modelIdentifierError(
        _ raw: String
    ) -> String? {
        Self.modelIdentifierError(raw, for: self)
    }

    static func validatedModelIdentifier(
        _ raw: String,
        for provider: AIProvider
    ) throws -> String {
        guard
            modelIdentifierError(raw, for: provider) == nil
        else {
            throw AIError.invalidModel
        }

        return normalizedModelIdentifier(raw)
    }

    func streamEndpoint(
        forModel raw: String
    ) throws -> URL {
        let model = try Self.validatedModelIdentifier(
            raw,
            for: self
        )

        switch self {
        case .openAI:
            guard let url = URL(
                string: "https://api.openai.com/v1/chat/completions"
            ) else {
                throw AIError.invalidResponse
            }

            return url

        case .anthropic:
            guard let url = URL(
                string: "https://api.anthropic.com/v1/messages"
            ) else {
                throw AIError.invalidResponse
            }

            return url

        case .gemini:
            var components = URLComponents()
            components.scheme = "https"
            components.host = "generativelanguage.googleapis.com"
            components.path = "/v1beta/models/\(model):streamGenerateContent"
            components.queryItems = [
                URLQueryItem(name: "alt", value: "sse")
            ]

            guard let url = components.url else {
                throw AIError.invalidModel
            }

            return url

        case .ollama:
            guard let url = URL(
                string: "http://localhost:11434/api/chat"
            ) else {
                throw AIError.invalidResponse
            }

            return url
        }
    }
}
