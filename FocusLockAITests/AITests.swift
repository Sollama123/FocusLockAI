import XCTest
@testable import FocusLockAI

final class AIProviderValidationTests: XCTestCase {
    func testNormalizesTrimmedModelIdentifier() {
        XCTAssertEqual(
            AIProvider.normalizedModelIdentifier("  gpt-4o-mini \n"),
            "gpt-4o-mini"
        )
        XCTAssertEqual(
            AIProvider.normalizedModelIdentifier("\t llava \t"),
            "llava"
        )
        XCTAssertEqual(
            AIProvider.normalizedModelIdentifier("   "),
            ""
        )
    }

    func testCommonModelValidationRules() {
        for provider in AIProvider.allCases {
            XCTAssertNotNil(
                AIProvider.modelIdentifierError("   ", for: provider),
                "\(provider) should reject an empty model"
            )
            XCTAssertTrue(
                AIProvider.modelIdentifierError("   ", for: provider)?
                    .contains("non-empty") == true
            )

            XCTAssertNotNil(
                AIProvider.modelIdentifierError(
                    String(repeating: "a", count: 201),
                    for: provider
                )
            )
            XCTAssertNil(
                AIProvider.modelIdentifierError(
                    String(repeating: "a", count: 200),
                    for: provider
                )
            )

            XCTAssertNotNil(
                AIProvider.modelIdentifierError("gpt-4\u{0007}o", for: provider),
                "\(provider) should reject control characters"
            )

            XCTAssertTrue(
                AIProvider.modelIdentifierError("gpt..4o", for: provider)?
                    .contains("..") == true
            )
        }
    }

    func testOpenAIAndAnthropicModelValidation() {
        for provider in [AIProvider.openAI, .anthropic] {
            XCTAssertNil(
                AIProvider.modelIdentifierError("  gpt-4o-mini  ", for: provider)
            )
            XCTAssertNil(
                AIProvider.modelIdentifierError("ft:gpt-4o:org:name", for: provider)
            )
            XCTAssertNil(
                AIProvider.modelIdentifierError("claude-3-5-sonnet-latest", for: provider)
            )
            XCTAssertNotNil(
                AIProvider.modelIdentifierError("gpt 4o", for: provider)
            )
            XCTAssertNotNil(
                AIProvider.modelIdentifierError("gpt/4o", for: provider)
            )
            XCTAssertNotNil(
                AIProvider.modelIdentifierError("-gpt-4o", for: provider)
            )
        }
    }

    func testGeminiRequiresBareModelID() {
        XCTAssertNil(
            AIProvider.modelIdentifierError("gemini-2.5-flash", for: .gemini)
        )
        XCTAssertNil(
            AIProvider.modelIdentifierError("  gemini-2.5-flash  ", for: .gemini)
        )

        let prefixed = AIProvider.modelIdentifierError(
            "models/gemini-2.5-flash",
            for: .gemini
        )
        XCTAssertNotNil(prefixed)
        XCTAssertTrue(prefixed?.contains("bare Gemini model ID") == true)

        XCTAssertNotNil(
            AIProvider.modelIdentifierError("gemini-2.5-flash/other", for: .gemini)
        )
        XCTAssertNotNil(
            AIProvider.modelIdentifierError("gemini 2.5", for: .gemini)
        )
        XCTAssertNotNil(
            AIProvider.modelIdentifierError("gemini-2.5-flash?", for: .gemini)
        )
    }

    func testOllamaModelValidationAllowsNamespacesAndTags() {
        XCTAssertNil(
            AIProvider.modelIdentifierError("llava", for: .ollama)
        )
        XCTAssertNil(
            AIProvider.modelIdentifierError("llama3.2:latest", for: .ollama)
        )
        XCTAssertNil(
            AIProvider.modelIdentifierError("library/llava", for: .ollama)
        )
        XCTAssertNil(
            AIProvider.modelIdentifierError("registry.example.com/team/model:v1", for: .ollama)
        )

        XCTAssertNotNil(
            AIProvider.modelIdentifierError("foo//bar", for: .ollama)
        )
        XCTAssertNotNil(
            AIProvider.modelIdentifierError("foo/", for: .ollama)
        )
        XCTAssertNotNil(
            AIProvider.modelIdentifierError("/llava", for: .ollama)
        )
        XCTAssertNotNil(
            AIProvider.modelIdentifierError("-llava", for: .ollama)
        )
        XCTAssertNotNil(
            AIProvider.modelIdentifierError("llava latest", for: .ollama)
        )
        XCTAssertTrue(
            AIProvider.modelIdentifierError("foo//bar", for: .ollama)?
                .contains("valid Ollama model name") == true
        )
        XCTAssertTrue(
            AIProvider.modelIdentifierError("llava latest", for: .ollama)?
                .contains("Ollama model names may contain") == true
        )
    }

    func testValidatedModelIdentifierThrowsInvalidModel() throws {
        XCTAssertEqual(
            try AIProvider.validatedModelIdentifier("  llava:latest ", for: .ollama),
            "llava:latest"
        )

        assertAIError(
            try AIProvider.validatedModelIdentifier("", for: .openAI),
            equals: .invalidModel
        )
        assertAIError(
            try AIProvider.validatedModelIdentifier("models/gemini-2.5-flash", for: .gemini),
            equals: .invalidModel
        )
        assertAIError(
            try AIProvider.validatedModelIdentifier("foo//bar", for: .ollama),
            equals: .invalidModel
        )
    }

    func testProviderDefaultsAndKeyRequirements() {
        XCTAssertEqual(AIProvider.openAI.defaultModel, "gpt-4o")
        XCTAssertEqual(AIProvider.anthropic.defaultModel, "claude-3-5-sonnet-latest")
        XCTAssertEqual(AIProvider.gemini.defaultModel, "gemini-2.5-flash")
        XCTAssertEqual(AIProvider.ollama.defaultModel, "llava")

        XCTAssertTrue(AIProvider.openAI.requiresAPIKey)
        XCTAssertTrue(AIProvider.anthropic.requiresAPIKey)
        XCTAssertTrue(AIProvider.gemini.requiresAPIKey)
        XCTAssertFalse(AIProvider.ollama.requiresAPIKey)

        XCTAssertEqual(AIProvider.openAI.keychainAccount, "openai")
        XCTAssertEqual(AIProvider.anthropic.keychainAccount, "anthropic")
        XCTAssertEqual(AIProvider.gemini.keychainAccount, "gemini")
        XCTAssertNotNil(AIProvider.openAI.keyURL)
        XCTAssertNotNil(AIProvider.anthropic.keyURL)
        XCTAssertNotNil(AIProvider.gemini.keyURL)
        XCTAssertNotNil(AIProvider.ollama.keyURL)
    }

    func testStreamEndpointsForEachProvider() throws {
        XCTAssertEqual(
            try AIProvider.openAI.streamEndpoint(forModel: "gpt-4o-mini").absoluteString,
            "https://api.openai.com/v1/chat/completions"
        )
        XCTAssertEqual(
            try AIProvider.anthropic.streamEndpoint(forModel: "claude-3-5-sonnet-latest").absoluteString,
            "https://api.anthropic.com/v1/messages"
        )
        XCTAssertEqual(
            try AIProvider.ollama.streamEndpoint(forModel: "llava").absoluteString,
            "http://localhost:11434/api/chat"
        )

        let gemini = try AIProvider.gemini.streamEndpoint(forModel: "gemini-2.5-flash")
        let components = try XCTUnwrap(URLComponents(url: gemini, resolvingAgainstBaseURL: false))

        XCTAssertEqual(components.scheme, "https")
        XCTAssertEqual(components.host, "generativelanguage.googleapis.com")
        XCTAssertEqual(
            components.path,
            "/v1beta/models/gemini-2.5-flash:streamGenerateContent"
        )
        XCTAssertEqual(
            components.queryItems,
            [URLQueryItem(name: "alt", value: "sse")]
        )

        assertAIError(
            try AIProvider.gemini.streamEndpoint(forModel: "models/gemini-2.5-flash"),
            equals: .invalidModel
        )
        assertAIError(
            try AIProvider.openAI.streamEndpoint(forModel: "bad model"),
            equals: .invalidModel
        )
        assertAIError(
            try AIProvider.ollama.streamEndpoint(forModel: "foo//bar"),
            equals: .invalidModel
        )
    }
}

final class AIStreamParserTests: XCTestCase {
    private func parse(
        provider: AIProvider,
        chunks: [String]
    ) throws -> [String] {
        var parser = AIStreamParser(provider: provider)
        var fragments: [String] = []

        for chunk in chunks {
            fragments.append(contentsOf: try parser.consume(chunk))
        }

        try parser.finish()
        return fragments
    }

    // MARK: OpenAI

    func testOpenAIParsesFragmentedChunksAndCRLFWithTerminalStop() throws {
        let fragments = try parse(
            provider: .openAI,
            chunks: [
                "data: {\"choices\":[{\"delta\":{\"con",
                "tent\":\"Hel\"}}]}\n\ndata: {\"choices\":[{\"delta\":{\"content\":\"lo\"}}]}\r\n",
                "data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n\ndata: [DONE]\n\n"
            ]
        )

        XCTAssertEqual(fragments, ["Hel", "lo"])
    }

    func testOpenAIAllowsUsageOnlyChunkAfterText() throws {
        let fragments = try parse(
            provider: .openAI,
            chunks: [
                "data: {\"choices\":[{\"delta\":{\"content\":\"Hi\"}}]}\n",
                "data: {\"choices\":[],\"usage\":{\"total_tokens\":5}}\n",
                "data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"stop\"}]}\n"
            ]
        )

        XCTAssertEqual(fragments, ["Hi"])
    }

    func testOpenAIRejectsLengthContentFilterAndMalformedPayloads() {
        assertAIError(
            try parse(
                provider: .openAI,
                chunks: [
                    "data: {\"choices\":[{\"delta\":{\"content\":\"Partial\"},\"finish_reason\":\"length\"}]}\n"
                ]
            ),
            equals: .truncatedResponse
        )

        assertAIError(
            try parse(
                provider: .openAI,
                chunks: [
                    "data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"content_filter\"}]}\n"
                ]
            ),
            equals: .contentBlocked
        )

        assertAIError(
            try parse(
                provider: .openAI,
                chunks: [
                    "data: {\"choices\":[{\"delta\":{},\"finish_reason\":\"other\"}]}\n"
                ]
            ),
            equals: .invalidResponse
        )

        assertAIError(
            try parse(
                provider: .openAI,
                chunks: ["data: {not valid json}\n"]
            ),
            equals: .invalidResponse
        )

        assertAIError(
            try parse(
                provider: .openAI,
                chunks: ["data: {\"unexpected\":true}\n"]
            ),
            equals: .invalidResponse
        )
    }

    func testOpenAIMapsStreamingErrorAndRequiresTerminalStop() {
        assertAIError(
            try parse(
                provider: .openAI,
                chunks: [
                    "data: {\"error\":{\"message\":\"Incorrect API key provided\",\"type\":\"invalid_request_error\"}}\n"
                ]
            ),
            equals: .invalidCredentials
        )

        assertAIError(
            try parse(
                provider: .openAI,
                chunks: [
                    "data: {\"error\":{\"code\":\"insufficient_quota\",\"message\":\"You exceeded your quota\"}}\n"
                ]
            ),
            equals: .insufficientCredits
        )

        do {
            var parser = AIStreamParser(provider: .openAI)
            let fragments = try parser.consume(
                "data: {\"choices\":[{\"delta\":{\"content\":\"Hi\"}}]}\n"
            )
            XCTAssertEqual(fragments, ["Hi"])

            XCTAssertThrowsError(try parser.finish()) { error in
                XCTAssertEqual(error as? AIError, .interruptedResponse)
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        assertAIError(
            try parse(provider: .openAI, chunks: []),
            equals: .emptyResponse
        )

        // A stream with no text but a terminal marker is still empty.
        assertAIError(
            try parse(
                provider: .openAI,
                chunks: ["data: [DONE]\n\n"]
            ),
            equals: .emptyResponse
        )
    }

    func testOpenAIIgnoresBlankCommentsAndNonDataLines() throws {
        let fragments = try parse(
            provider: .openAI,
            chunks: [
                "\n: keep-alive\nevent: ping\nid: 5\nretry: 1000\n\n",
                "data: {\"choices\":[{\"delta\":{\"content\":\"OK\"},\"finish_reason\":\"stop\"}]}\n"
            ]
        )

        XCTAssertEqual(fragments, ["OK"])
    }

    // MARK: Anthropic

    func testAnthropicParsesStartDeltaAndStopEvents() throws {
        let fragments = try parse(
            provider: .anthropic,
            chunks: [
                "event: message_start\ndata: {\"type\":\"message_start\"}\n\n: keep-alive\n",
                "data: {\"type\":\"content_block_start\",\"content_block\":{\"text\":\"Hel\"}}\n\n",
                "data: {\"type\":\"content_block_del",
                "ta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"lo\"}}\n\n",
                "data: {\"type\":\"content_block_stop\"}\n\n",
                "data: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"end_turn\"}}\n\n",
                "data: {\"type\":\"message_stop\"}\n\n"
            ]
        )

        XCTAssertEqual(fragments, ["Hel", "lo"])
    }

    func testAnthropicStopReasonAndErrorClassification() {
        assertAIError(
            try parse(
                provider: .anthropic,
                chunks: [
                    "data: {\"type\":\"content_block_delta\",\"delta\":{\"text\":\"Partial\"}}\n",
                    "data: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"max_tokens\"}}\n"
                ]
            ),
            equals: .truncatedResponse
        )

        assertAIError(
            try parse(
                provider: .anthropic,
                chunks: [
                    "data: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"refusal\"}}\n"
                ]
            ),
            equals: .contentBlocked
        )

        assertAIError(
            try parse(
                provider: .anthropic,
                chunks: [
                    "data: {\"type\":\"error\",\"error\":{\"type\":\"authentication_error\",\"message\":\"invalid x-api-key\"}}\n"
                ]
            ),
            equals: .invalidCredentials
        )

        assertAIError(
            try parse(
                provider: .anthropic,
                chunks: [
                    "data: {\"type\":\"error\",\"error\":{\"type\":\"overloaded_error\",\"message\":\"Overloaded\"}}\n"
                ]
            ),
            equals: .requestFailed
        )

        assertAIError(
            try parse(
                provider: .anthropic,
                chunks: ["data: {\"payload\":\"missing type\"}\n"]
            ),
            equals: .invalidResponse
        )
    }

    func testAnthropicRequiresMessageStopAndText() throws {
        do {
            var parser = AIStreamParser(provider: .anthropic)
            let fragments = try parser.consume(
                "data: {\"type\":\"content_block_delta\",\"delta\":{\"text\":\"Hi\"}}\n"
            )
            XCTAssertEqual(fragments, ["Hi"])

            XCTAssertThrowsError(try parser.finish()) { error in
                XCTAssertEqual(error as? AIError, .interruptedResponse)
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        // Two events in separate calls: message_stop on its own.
        do {
            var parser = AIStreamParser(provider: .anthropic)
            _ = try parser.consume("data: {\"type\":\"message_start\"}\n")
            _ = try parser.consume("data: {\"type\":\"message_stop\"}\n")
            XCTAssertThrowsError(try parser.finish()) { error in
                XCTAssertEqual(error as? AIError, .emptyResponse)
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        // Unknown stop reasons are accepted once message_stop arrives.
        let fragments = try parse(
            provider: .anthropic,
            chunks: [
                "data: {\"type\":\"content_block_delta\",\"delta\":{\"text\":\"Done\"}}\n",
                "data: {\"type\":\"message_delta\",\"delta\":{\"stop_reason\":\"stop_sequence\"}}\n",
                "data: {\"type\":\"message_stop\"}\n"
            ]
        )
        XCTAssertEqual(fragments, ["Done"])
    }

    // MARK: Gemini

    func testGeminiParsesFragmentsSkipsThoughtsAndFinishesOnStop() throws {
        let fragments = try parse(
            provider: .gemini,
            chunks: [
                "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Hel\"},{\"thought\":true,\"text\":\"hidden\"}]}}]}\n\nda",
                "ta: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"lo\"}]},\"finishReason\":\"STOP\"}]}\n\n"
            ]
        )

        XCTAssertEqual(fragments, ["Hel", "lo"])
    }

    func testGeminiHandlesBlockedTruncatedMalformedAndUsageOnlyResponses() {
        assertAIError(
            try parse(
                provider: .gemini,
                chunks: [
                    "data: {\"promptFeedback\":{\"blockReason\":\"SAFETY\"}}\n"
                ]
            ),
            equals: .contentBlocked
        )

        assertAIError(
            try parse(
                provider: .gemini,
                chunks: [
                    "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Partial\"}]},\"finishReason\":\"SAFETY\"}]}\n"
                ]
            ),
            equals: .contentBlocked
        )

        assertAIError(
            try parse(
                provider: .gemini,
                chunks: [
                    "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Partial\"}]},\"finishReason\":\"MAX_TOKENS\"}]}\n"
                ]
            ),
            equals: .truncatedResponse
        )

        assertAIError(
            try parse(
                provider: .gemini,
                chunks: [
                    "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Partial\"}]},\"finishReason\":\"OTHER\"}]}\n"
                ]
            ),
            equals: .invalidResponse
        )

        assertAIError(
            try parse(
                provider: .gemini,
                chunks: ["data: {\"unexpected\":true}\n"]
            ),
            equals: .invalidResponse
        )

        assertAIError(
            try parse(
                provider: .gemini,
                chunks: [
                    "data: {\"error\":{\"code\":429,\"status\":\"RESOURCE_EXHAUSTED\",\"message\":\"Quota exceeded\"}}\n"
                ]
            ),
            equals: .rateLimited
        )

        assertAIError(
            try parse(
                provider: .gemini,
                chunks: ["data: {\"candidates\":[{\"finishReason\":\"STOP\"}]}\n"]
            ),
            equals: .emptyResponse
        )

        assertAIError(
            try parse(
                provider: .gemini,
                chunks: ["data: [DONE]\n"]
            ),
            equals: .invalidResponse
        )
    }

    func testGeminiRequiresFinishReasonAndAcceptsUsageMetadata() throws {
        do {
            var parser = AIStreamParser(provider: .gemini)
            let fragments = try parser.consume(
                "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Hi\"}]}}]}\n"
            )
            XCTAssertEqual(fragments, ["Hi"])

            XCTAssertThrowsError(try parser.finish()) { error in
                XCTAssertEqual(error as? AIError, .interruptedResponse)
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        let fragments = try parse(
            provider: .gemini,
            chunks: [
                "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Hi\"}]}}]}\n",
                "data: {\"usageMetadata\":{\"totalTokenCount\":3}}\n",
                "data: {\"candidates\":[{\"content\":{\"parts\":[]},\"finishReason\":\"STOP\"}]}\n"
            ]
        )
        XCTAssertEqual(fragments, ["Hi"])
    }

    // MARK: Ollama

    func testOllamaParsesFragmentedNDJSONAndTerminalDone() throws {
        let fragments = try parse(
            provider: .ollama,
            chunks: [
                "{\"message\":{\"role\":\"assistant\",\"content\":\"Hel\"},\"done\":false}\n\n{\"message\":{\"cont",
                "ent\":\"lo\"},\"done\":true,\"done_reason\":\"stop\"}\n"
            ]
        )

        XCTAssertEqual(fragments, ["Hel", "lo"])
    }

    func testOllamaLengthDoneAndErrors() {
        assertAIError(
            try parse(
                provider: .ollama,
                chunks: [
                    "{\"message\":{\"content\":\"Partial\"},\"done\":true,\"done_reason\":\"length\"}\n"
                ]
            ),
            equals: .truncatedResponse
        )

        assertAIError(
            try parse(
                provider: .ollama,
                chunks: ["{\"error\":\"model not found\"}\n"]
            ),
            equals: .modelUnavailable
        )

        assertAIError(
            try parse(
                provider: .ollama,
                chunks: ["{\"error\":{\"message\":\"could not connect to ollama\"}}\n"]
            ),
            equals: .localOllamaUnavailable
        )

        assertAIError(
            try parse(
                provider: .ollama,
                chunks: ["not json at all\n"]
            ),
            equals: .invalidResponse
        )

        assertAIError(
            try parse(
                provider: .ollama,
                chunks: ["{\"unexpected\":true}\n"]
            ),
            equals: .invalidResponse
        )
    }

    func testOllamaRequiresDoneAndText() throws {
        do {
            var parser = AIStreamParser(provider: .ollama)
            let fragments = try parser.consume(
                "{\"message\":{\"content\":\"Hi\"},\"done\":false}\n"
            )
            XCTAssertEqual(fragments, ["Hi"])

            XCTAssertThrowsError(try parser.finish()) { error in
                XCTAssertEqual(error as? AIError, .interruptedResponse)
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        assertAIError(
            try parse(provider: .ollama, chunks: []),
            equals: .emptyResponse
        )

        assertAIError(
            try parse(
                provider: .ollama,
                chunks: ["{\"done\":true}\n"]
            ),
            equals: .emptyResponse
        )
    }
}

final class AIErrorMapperTests: XCTestCase {
    func testHTTPStatusMapping() {
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 401, body: "raw secret body", provider: .openAI),
            .invalidCredentials
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 403, body: "", provider: .anthropic),
            .invalidCredentials
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 402, body: "", provider: .openAI),
            .insufficientCredits
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 413, body: "", provider: .openAI),
            .contextTooLarge
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 404, body: "", provider: .gemini),
            .modelUnavailable
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 408, body: "", provider: .openAI),
            .timedOut
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 429, body: "slow down", provider: .openAI),
            .rateLimited
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 429, body: "insufficient_quota", provider: .openAI),
            .insufficientCredits
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 400, body: "maximum context length exceeded", provider: .openAI),
            .contextTooLarge
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 400, body: "image format not supported", provider: .anthropic),
            .unsupportedImage
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 400, body: "The model does not exist", provider: .openAI),
            .modelUnavailable
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 400, body: "blocked by content policy", provider: .openAI),
            .contentBlocked
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 422, body: "unprocessable", provider: .openAI),
            .server(422)
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 503, body: "", provider: .openAI),
            .server(503)
        )
        XCTAssertEqual(
            AIErrorMapper.mapHTTP(status: 418, body: "", provider: .ollama),
            .server(418)
        )
    }

    func testHTTPErrorsNeverEmbedRawProviderBody() {
        let body = "INTERNAL_SECRET_PROVIDER_BODY_12345"
        let error = AIErrorMapper.mapHTTP(status: 500, body: body, provider: .openAI)
        let description = error.errorDescription ?? ""

        XCTAssertFalse(description.contains(body))
        XCTAssertTrue(description.contains("500"))
        XCTAssertFalse(error.localizedDescription.contains(body))
    }

    func testProviderMessageMapping() {
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("   ", provider: .openAI),
            .requestFailed
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("Maximum context length exceeded", provider: .openAI),
            .contextTooLarge
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("input is too long", provider: .anthropic),
            .contextTooLarge
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("This model does not support images", provider: .openAI),
            .unsupportedImage
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("vision is disabled", provider: .openAI),
            .unsupportedImage
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("insufficient_quota: billing hard limit", provider: .openAI),
            .insufficientCredits
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("invalid x-api-key", provider: .anthropic),
            .invalidCredentials
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("rate_limit_error", provider: .anthropic),
            .rateLimited
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("resource_exhausted", provider: .gemini),
            .rateLimited
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("response blocked by safety filters", provider: .gemini),
            .contentBlocked
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("model_not_found", provider: .openAI),
            .modelUnavailable
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("could not connect to server", provider: .ollama),
            .localOllamaUnavailable
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("connection refused", provider: .openAI),
            .networkUnavailable
        )
        XCTAssertEqual(
            AIErrorMapper.mapProviderMessage("something totally unexpected", provider: .openAI),
            .requestFailed
        )
    }

    func testTransportErrorMapping() {
        XCTAssertEqual(
            AIErrorMapper.mapTransport(URLError(.cancelled), provider: .openAI),
            .interruptedResponse
        )
        XCTAssertEqual(
            AIErrorMapper.mapTransport(URLError(.timedOut), provider: .openAI),
            .timedOut
        )
        XCTAssertEqual(
            AIErrorMapper.mapTransport(URLError(.cannotConnectToHost), provider: .ollama),
            .localOllamaUnavailable
        )
        XCTAssertEqual(
            AIErrorMapper.mapTransport(URLError(.cannotFindHost), provider: .ollama),
            .localOllamaUnavailable
        )
        XCTAssertEqual(
            AIErrorMapper.mapTransport(URLError(.cannotConnectToHost), provider: .openAI),
            .networkUnavailable
        )
        XCTAssertEqual(
            AIErrorMapper.mapTransport(URLError(.networkConnectionLost), provider: .openAI),
            .networkUnavailable
        )
        XCTAssertEqual(
            AIErrorMapper.mapTransport(URLError(.notConnectedToInternet), provider: .anthropic),
            .networkUnavailable
        )
        XCTAssertEqual(
            AIErrorMapper.mapTransport(URLError(.badServerResponse), provider: .openAI),
            .networkUnavailable
        )
    }

    func testUnknownErrorMappingPreservesAIError() {
        XCTAssertEqual(
            AIErrorMapper.mapUnknown(AIError.contentBlocked),
            .contentBlocked
        )
        XCTAssertEqual(
            AIErrorMapper.mapUnknown(NSError(domain: "test", code: 1)),
            .requestFailed
        )
    }

    func testEveryAIErrorHasNonEmptyLocalizedDescription() {
        let errors: [AIError] = [
            .missingKey,
            .invalidCredentials,
            .insufficientCredits,
            .rateLimited,
            .modelUnavailable,
            .unsupportedImage,
            .contextTooLarge,
            .networkUnavailable,
            .localOllamaUnavailable,
            .timedOut,
            .interruptedResponse,
            .truncatedResponse,
            .contentBlocked,
            .invalidResponse,
            .invalidModel,
            .emptyResponse,
            .requestFailed,
            .server(500)
        ]

        for error in errors {
            XCTAssertFalse(
                (error.errorDescription ?? "").isEmpty,
                "Missing description for \(error)"
            )
        }
    }
}
