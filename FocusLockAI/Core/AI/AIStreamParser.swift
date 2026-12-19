import Foundation

struct AIStreamParser {
    let provider: AIProvider

    private var buffer = ""
    private var receivedText = false
    private var terminal = false
    private var anthropicStopReason: String?

    init(provider: AIProvider) {
        self.provider = provider
    }

    mutating func consume(
        _ chunk: String
    ) throws -> [String] {
        buffer += chunk

        var fragments: [String] = []

        // Swift treats CRLF as one grapheme cluster, so a plain "\n" search
        // misses the line ending in "\r\n". Match every line-ending form.
        while let newline = buffer.firstIndex(where: {
            $0 == "\n" || $0 == "\r\n" || $0 == "\r"
        }) {
            let rawLine = String(buffer[buffer.startIndex..<newline])
            let end = buffer.index(after: newline)
            buffer.removeSubrange(buffer.startIndex..<end)

            let line = rawLine.hasSuffix("\r")
                ? String(rawLine.dropLast())
                : rawLine

            fragments.append(
                contentsOf: try process(line: line)
            )
        }

        return fragments
    }

    mutating func finish() throws {
        if !buffer.isEmpty {
            let line = buffer
            buffer = ""

            _ = try process(
                line: line.hasSuffix("\r")
                    ? String(line.dropLast())
                    : line
            )
        }

        guard receivedText else {
            throw AIError.emptyResponse
        }

        guard terminal else {
            throw AIError.interruptedResponse
        }
    }

    private mutating func process(
        line: String
    ) throws -> [String] {
        guard !terminal else {
            return []
        }

        if provider == .ollama {
            let trimmed = line.trimmingCharacters(
                in: .whitespaces
            )

            guard !trimmed.isEmpty else {
                return []
            }

            return try processOllama(line: trimmed)
        }

        let trimmed = line.trimmingCharacters(
            in: .whitespaces
        )

        if trimmed.isEmpty || trimmed.hasPrefix(":") {
            return []
        }

        guard trimmed.hasPrefix("data:") else {
            // SSE metadata such as event:, id:, and retry: is ignored.
            return []
        }

        let payload = String(trimmed.dropFirst(5))
            .trimmingCharacters(in: .whitespaces)

        if payload.isEmpty {
            return []
        }

        if payload == "[DONE]" {
            guard provider == .openAI else {
                throw AIError.invalidResponse
            }

            terminal = true
            return []
        }

        guard
            let data = payload.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(
                with: data
            ) as? [String: Any]
        else {
            throw AIError.invalidResponse
        }

        switch provider {
        case .openAI:
            return try processOpenAI(object)
        case .anthropic:
            return try processAnthropic(object)
        case .gemini:
            return try processGemini(object)
        case .ollama:
            return try processOllama(line: trimmed)
        }
    }

    private mutating func processOpenAI(
        _ object: [String: Any]
    ) throws -> [String] {
        if let error = object["error"] {
            throw mapError(error)
        }

        guard let choices = object["choices"] as? [[String: Any]] else {
            if object["usage"] != nil {
                return []
            }

            throw AIError.invalidResponse
        }

        guard let choice = choices.first else {
            return []
        }

        var fragments: [String] = []

        if let delta = choice["delta"] as? [String: Any],
           let content = delta["content"] as? String,
           !content.isEmpty {
            fragments.append(content)
            receivedText = true
        }

        if let finish = choice["finish_reason"] as? String {
            switch finish {
            case "stop":
                terminal = true
            case "length":
                throw AIError.truncatedResponse
            case "content_filter":
                throw AIError.contentBlocked
            default:
                throw AIError.invalidResponse
            }
        }

        return fragments
    }

    private mutating func processAnthropic(
        _ object: [String: Any]
    ) throws -> [String] {
        if let error = object["error"] {
            throw mapError(error)
        }

        guard let type = object["type"] as? String else {
            throw AIError.invalidResponse
        }

        switch type {
        case "content_block_delta":
            guard let delta = object["delta"] as? [String: Any] else {
                throw AIError.invalidResponse
            }

            if let text = delta["text"] as? String,
               !text.isEmpty {
                receivedText = true
                return [text]
            }

            return []

        case "content_block_start":
            guard let block = object["content_block"] as? [String: Any] else {
                return []
            }

            if let text = block["text"] as? String,
               !text.isEmpty {
                receivedText = true
                return [text]
            }

            return []

        case "message_delta":
            if let delta = object["delta"] as? [String: Any],
               let reason = delta["stop_reason"] as? String {
                switch reason {
                case "max_tokens":
                    throw AIError.truncatedResponse
                case "refusal":
                    throw AIError.contentBlocked
                default:
                    anthropicStopReason = reason
                }
            }

            return []

        case "message_stop":
            if anthropicStopReason == "max_tokens" {
                throw AIError.truncatedResponse
            }

            if anthropicStopReason == "refusal" {
                throw AIError.contentBlocked
            }

            terminal = true
            return []

        case "error":
            if let error = object["error"] {
                throw mapError(error)
            }

            throw AIError.invalidResponse

        case "ping", "message_start", "content_block_stop":
            return []

        default:
            return []
        }
    }

    private mutating func processGemini(
        _ object: [String: Any]
    ) throws -> [String] {
        if let error = object["error"] {
            throw mapError(error)
        }

        if let feedback = object["promptFeedback"] as? [String: Any],
           let block = feedback["blockReason"] as? String,
           !block.isEmpty {
            throw AIError.contentBlocked
        }

        guard let candidates = object["candidates"] as? [[String: Any]] else {
            if object["usageMetadata"] != nil || object["promptFeedback"] != nil {
                return []
            }

            throw AIError.invalidResponse
        }

        guard let candidate = candidates.first else {
            return []
        }

        var fragments: [String] = []

        if let content = candidate["content"] as? [String: Any],
           let parts = content["parts"] as? [[String: Any]] {
            for part in parts {
                if part["thought"] as? Bool == true {
                    continue
                }

                if let text = part["text"] as? String,
                   !text.isEmpty {
                    fragments.append(text)
                }
            }
        }

        if let finish = candidate["finishReason"] as? String {
            switch finish.uppercased() {
            case "STOP":
                terminal = true

            case "MAX_TOKENS":
                throw AIError.truncatedResponse

            case "SAFETY", "RECITATION", "PROHIBITED_CONTENT",
                 "BLOCKLIST", "SPII", "IMAGE_SAFETY":
                throw AIError.contentBlocked

            default:
                throw AIError.invalidResponse
            }
        }

        if !fragments.isEmpty {
            receivedText = true
        }

        return fragments
    }

    private mutating func processOllama(
        line: String
    ) throws -> [String] {
        guard
            let data = line.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(
                with: data
            ) as? [String: Any]
        else {
            throw AIError.invalidResponse
        }

        if let error = object["error"] {
            throw mapError(error)
        }

        var fragments: [String] = []

        if let message = object["message"] as? [String: Any],
           let content = message["content"] as? String,
           !content.isEmpty {
            fragments.append(content)
            receivedText = true
        }

        if let done = object["done"] as? Bool {
            if done {
                if let reason = object["done_reason"] as? String,
                   reason.lowercased() == "length" {
                    throw AIError.truncatedResponse
                }

                terminal = true
            }

            return fragments
        }

        if object["message"] != nil {
            return fragments
        }

        throw AIError.invalidResponse
    }

    private func mapError(
        _ value: Any
    ) -> AIError {
        if let message = value as? String {
            return AIErrorMapper.mapProviderMessage(
                message,
                provider: provider
            )
        }

        if let object = value as? [String: Any] {
            let parts = [
                object["code"].map { "\($0)" },
                object["type"] as? String,
                object["status"] as? String,
                object["message"] as? String
            ]
            .compactMap { $0 }

            return AIErrorMapper.mapProviderMessage(
                parts.joined(separator: " "),
                provider: provider
            )
        }

        return .invalidResponse
    }
}
