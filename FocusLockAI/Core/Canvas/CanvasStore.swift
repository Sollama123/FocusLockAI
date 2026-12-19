import Foundation
import Observation

@MainActor
@Observable
final class CanvasStore {
    private let service: any CanvasServicing
    private let preferences: AppPreferences
    private let credentials: any CanvasCredentialStoring
    private let cache: CanvasSnapshotCache?

    private(set) var dashboard: CanvasDashboard?
    private(set) var hasToken = false
    private(set) var isConfigured = false
    private(set) var isLoading = false

    var errorMessage: String?
    var statusMessage: String?

    init(
        service: any CanvasServicing = LiveCanvasService.shared,
        preferences: AppPreferences = AppPreferences(),
        credentials: any CanvasCredentialStoring = KeychainCanvasCredentials(),
        cache: CanvasSnapshotCache? = .default
    ) {
        self.service = service
        self.preferences = preferences
        self.credentials = credentials
        self.cache = cache
        dashboard = cache?.load()
    }

    var savedBaseURL: URL? {
        preferences.loadCanvasBaseURL()
    }

    var savedBaseURLText: String {
        savedBaseURL?.absoluteString ?? ""
    }

    var isConnected: Bool {
        hasToken && savedBaseURL != nil
    }

    func refreshCredentialState() async {
        do {
            let token = try await credentials.readToken()
            hasToken = (token?.isEmpty == false)
        } catch {
            hasToken = false
            errorMessage = "Could not read the Canvas token from Keychain: \(error.localizedDescription)"
        }

        isConfigured = hasToken && savedBaseURL != nil
    }

    @discardableResult
    func saveConnection(
        baseURLText rawURL: String,
        token rawToken: String
    ) async -> Bool {
        errorMessage = nil
        statusMessage = nil

        guard
            let baseURL = CanvasConfiguration.normalizedBaseURL(
                from: rawURL
            )
        else {
            errorMessage = CanvasError.invalidBaseURL.localizedDescription
            return false
        }

        let typedToken = rawToken.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        var candidateToken = typedToken

        if candidateToken.isEmpty {
            do {
                candidateToken = try await credentials.readToken() ?? ""
            } catch {
                errorMessage = error.localizedDescription
                return false
            }
        }

        guard !candidateToken.isEmpty else {
            errorMessage = CanvasError.missingToken.localizedDescription
            return false
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let result = try await service.fetchDashboard(
                baseURL: baseURL,
                token: candidateToken
            )

            if !typedToken.isEmpty {
                try await credentials.saveToken(typedToken)
            }

            preferences.saveCanvasBaseURL(baseURL)
            dashboard = result
            hasToken = true
            isConfigured = true
            statusMessage = "Connected as \(result.user.name)."
            saveToCache(result)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func sync() async -> Bool {
        guard !isLoading else {
            return false
        }

        errorMessage = nil
        statusMessage = nil

        guard let baseURL = savedBaseURL else {
            errorMessage = CanvasError.invalidBaseURL.localizedDescription
            return false
        }

        isLoading = true
        defer { isLoading = false }

        do {
            guard
                let token = try await credentials.readToken(),
                !token.isEmpty
            else {
                hasToken = false
                isConfigured = false
                errorMessage = "No Canvas token is saved. Connect Canvas again."
                return false
            }

            hasToken = true

            let result = try await service.fetchDashboard(
                baseURL: baseURL,
                token: token
            )

            dashboard = result
            isConfigured = true
            statusMessage = "Synced \(result.courses.count) course\(result.courses.count == 1 ? "" : "s")."
            saveToCache(result)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func disconnect() async {
        errorMessage = nil
        statusMessage = nil

        do {
            try await credentials.deleteToken()
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        preferences.saveCanvasBaseURL(nil)
        dashboard = nil
        hasToken = false
        isConfigured = false
        cache?.clear()
        statusMessage = "Canvas disconnected."
    }

    private func saveToCache(
        _ dashboard: CanvasDashboard
    ) {
        // A cache failure must never turn a successful sync into an error.
        do {
            try cache?.save(dashboard)
        } catch {
            // The fresh dashboard is still held in memory.
        }
    }
}
