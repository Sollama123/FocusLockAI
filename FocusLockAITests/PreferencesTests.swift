import XCTest
@testable import FocusLockAI

final class AppPreferencesTests: XCTestCase {
    private func makeDefaults() -> (UserDefaults, AppPreferences, String) {
        let suite = "FocusLockAITests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, AppPreferences(defaults: defaults), suite)
    }

    func testFreshPreferencesUseValidatedDefaults() {
        let (_, preferences, _) = makeDefaults()

        XCTAssertEqual(preferences.loadProvider(), .openAI)
        XCTAssertEqual(preferences.loadDuration(), 50)

        for provider in AIProvider.allCases {
            XCTAssertEqual(
                preferences.loadModel(for: provider),
                provider.defaultModel
            )
        }
    }

    func testProviderPersistenceAcrossInstances() {
        let (defaults, preferences, _) = makeDefaults()

        XCTAssertEqual(preferences.loadProvider(), .openAI)

        preferences.saveProvider(.anthropic)

        XCTAssertEqual(preferences.loadProvider(), .anthropic)

        let reloaded = AppPreferences(defaults: defaults)
        XCTAssertEqual(reloaded.loadProvider(), .anthropic)

        preferences.saveProvider(.ollama)
        XCTAssertEqual(AppPreferences(defaults: defaults).loadProvider(), .ollama)
    }

    func testPerProviderModelPersistenceNormalizesAndIsolates() {
        let (defaults, preferences, _) = makeDefaults()

        preferences.saveModel("  gpt-4o-mini \n", for: .openAI)
        preferences.saveModel("claude-3-5-sonnet-latest", for: .anthropic)
        preferences.saveModel("llama3.2:latest", for: .ollama)

        XCTAssertEqual(preferences.loadModel(for: .openAI), "gpt-4o-mini")
        XCTAssertEqual(
            preferences.loadModel(for: .anthropic),
            "claude-3-5-sonnet-latest"
        )
        XCTAssertEqual(preferences.loadModel(for: .ollama), "llama3.2:latest")
        XCTAssertEqual(preferences.loadModel(for: .gemini), AIProvider.gemini.defaultModel)

        let reloaded = AppPreferences(defaults: defaults)
        XCTAssertEqual(reloaded.loadModel(for: .openAI), "gpt-4o-mini")
        XCTAssertEqual(reloaded.loadModel(for: .anthropic), "claude-3-5-sonnet-latest")
        XCTAssertEqual(reloaded.loadModel(for: .ollama), "llama3.2:latest")
        XCTAssertEqual(reloaded.loadModel(for: .gemini), AIProvider.gemini.defaultModel)
    }

    func testInvalidModelIsRejectedWithoutOverwritingSavedValue() {
        let (_, preferences, _) = makeDefaults()

        preferences.saveModel("gpt-4o-mini", for: .openAI)
        preferences.saveModel("gpt 4o with spaces", for: .openAI)
        preferences.saveModel("   ", for: .openAI)
        preferences.saveModel(String(repeating: "x", count: 201), for: .openAI)

        XCTAssertEqual(preferences.loadModel(for: .openAI), "gpt-4o-mini")

        // Gemini rejects a models/ prefix.
        preferences.saveModel("gemini-2.5-flash", for: .gemini)
        preferences.saveModel("models/gemini-2.5-flash", for: .gemini)
        XCTAssertEqual(preferences.loadModel(for: .gemini), "gemini-2.5-flash")

        // Ollama uses its own validation rules and may save namespace forms.
        preferences.saveModel("library/llava:latest", for: .ollama)
        XCTAssertEqual(preferences.loadModel(for: .ollama), "library/llava:latest")

        preferences.saveModel("foo//bar", for: .ollama)
        XCTAssertEqual(preferences.loadModel(for: .ollama), "library/llava:latest")
    }

    func testInvalidStoredValuesFallBackToDefaults() {
        let (defaults, preferences, _) = makeDefaults()

        defaults.set("Not A Provider", forKey: "focuslock.selectedProvider")
        defaults.set("bad model with spaces", forKey: "focuslock.model.openai")
        defaults.set("models/gemini-2.5-flash", forKey: "focuslock.model.gemini")
        defaults.set(0, forKey: "focuslock.durationMinutes")

        XCTAssertEqual(preferences.loadProvider(), .openAI)
        XCTAssertEqual(preferences.loadModel(for: .openAI), AIProvider.openAI.defaultModel)
        XCTAssertEqual(preferences.loadModel(for: .gemini), AIProvider.gemini.defaultModel)
        XCTAssertEqual(preferences.loadDuration(), 50)

        defaults.set(241, forKey: "focuslock.durationMinutes")
        XCTAssertEqual(preferences.loadDuration(), 50)

        defaults.set(-10, forKey: "focuslock.durationMinutes")
        XCTAssertEqual(preferences.loadDuration(), 50)

        defaults.set(25, forKey: "focuslock.durationMinutes")
        XCTAssertEqual(preferences.loadDuration(), 25)
    }

    func testDurationPersistenceAndBounds() {
        let (defaults, preferences, _) = makeDefaults()

        preferences.saveDuration(25)
        XCTAssertEqual(preferences.loadDuration(), 25)
        XCTAssertEqual(AppPreferences(defaults: defaults).loadDuration(), 25)

        preferences.saveDuration(1)
        XCTAssertEqual(preferences.loadDuration(), 1)

        preferences.saveDuration(240)
        XCTAssertEqual(preferences.loadDuration(), 240)

        // Out-of-range saves are ignored and do not overwrite the last valid value.
        preferences.saveDuration(0)
        preferences.saveDuration(241)
        preferences.saveDuration(-5)
        XCTAssertEqual(preferences.loadDuration(), 240)
    }
}
