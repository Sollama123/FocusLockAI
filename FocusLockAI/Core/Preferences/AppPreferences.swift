import Foundation

struct AppPreferences {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadProvider() -> AIProvider {
        guard
            let raw = defaults.string(forKey: Keys.provider),
            let provider = AIProvider(rawValue: raw)
        else {
            return .openAI
        }

        return provider
    }

    func saveProvider(_ provider: AIProvider) {
        defaults.set(provider.rawValue, forKey: Keys.provider)
    }

    func loadModel(for provider: AIProvider) -> String {
        guard
            let stored = defaults.string(forKey: Keys.model(provider)),
            AIProvider.modelIdentifierError(
                stored,
                for: provider
            ) == nil
        else {
            return provider.defaultModel
        }

        let model = AIProvider.normalizedModelIdentifier(stored)

        // The old Anthropic default has been retired by the provider.
        if provider == .anthropic, model == "claude-3-5-sonnet-latest" {
            return provider.defaultModel
        }

        return model
    }

    func saveModel(
        _ model: String,
        for provider: AIProvider
    ) {
        guard
            AIProvider.modelIdentifierError(
                model,
                for: provider
            ) == nil
        else {
            return
        }

        defaults.set(
            AIProvider.normalizedModelIdentifier(model),
            forKey: Keys.model(provider)
        )
    }

    func loadDuration() -> Int {
        let stored = defaults.integer(
            forKey: Keys.durationMinutes
        )

        guard (1...240).contains(stored) else {
            return 50
        }

        return stored
    }

    func saveDuration(_ minutes: Int) {
        guard (1...240).contains(minutes) else {
            return
        }

        defaults.set(minutes, forKey: Keys.durationMinutes)
    }

    func loadCanvasBaseURL() -> URL? {
        guard
            let raw = defaults.string(
                forKey: Keys.canvasBaseURL
            )
        else {
            return nil
        }

        return CanvasConfiguration.normalizedBaseURL(from: raw)
    }

    func saveCanvasBaseURL(_ url: URL?) {
        if let url {
            defaults.set(
                url.absoluteString,
                forKey: Keys.canvasBaseURL
            )
        } else {
            defaults.removeObject(
                forKey: Keys.canvasBaseURL
            )
        }
    }

    private enum Keys {
        static let provider = "focuslock.selectedProvider"
        static let durationMinutes = "focuslock.durationMinutes"
        static let canvasBaseURL = "focuslock.canvasBaseURL"

        static func model(_ provider: AIProvider) -> String {
            "focuslock.model.\(provider.keychainAccount)"
        }
    }
}
