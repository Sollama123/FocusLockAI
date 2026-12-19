import Foundation

protocol CanvasServicing: Sendable {
    func fetchDashboard(
        baseURL: URL,
        token: String
    ) async throws -> CanvasDashboard
}

protocol CanvasCredentialStoring: Sendable {
    func readToken() async throws -> String?
    func saveToken(_ token: String) async throws
    func deleteToken() async throws
}

struct KeychainCanvasCredentials: CanvasCredentialStoring {
    func readToken() async throws -> String? {
        try await KeychainHelper.shared.read(
            account: CanvasConfiguration.tokenAccount
        )
    }

    func saveToken(_ token: String) async throws {
        try await KeychainHelper.shared.save(
            token,
            account: CanvasConfiguration.tokenAccount
        )
    }

    func deleteToken() async throws {
        try await KeychainHelper.shared.delete(
            account: CanvasConfiguration.tokenAccount
        )
    }
}

struct CanvasSnapshotCache: Sendable {
    let fileURL: URL

    static let `default` = CanvasSnapshotCache(
        fileURL: FileManager.default
            .urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            )[0]
            .appendingPathComponent(
                "FocusLockAI",
                isDirectory: true
            )
            .appendingPathComponent("canvas-dashboard.json")
    )

    func load() -> CanvasDashboard? {
        guard let data = try? Data(contentsOf: fileURL) else {
            return nil
        }

        return try? JSONDecoder().decode(
            CanvasDashboard.self,
            from: data
        )
    }

    func save(
        _ dashboard: CanvasDashboard
    ) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let data = try JSONEncoder().encode(dashboard)
        try data.write(
            to: fileURL,
            options: [.atomic]
        )
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

/// Read-only Canvas REST client. Every request is a GET, and the token is only
/// ever sent to the configured Canvas host.
final class LiveCanvasService: CanvasServicing, @unchecked Sendable {
    static let shared = LiveCanvasService()

    private let session: URLSession
    private let maximumPages = 50

    init(
        configuration: URLSessionConfiguration = .ephemeral
    ) {
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 45
        configuration.urlCache = nil

        session = URLSession(
            configuration: configuration,
            delegate: RedirectBlocker(),
            delegateQueue: nil
        )
    }

    func fetchDashboard(
        baseURL: URL,
        token: String
    ) async throws -> CanvasDashboard {
        let trimmedToken = token.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !trimmedToken.isEmpty else {
            throw CanvasError.missingToken
        }

        let user = try await fetchUser(
            baseURL: baseURL,
            token: trimmedToken
        )

        let courses = try await fetchCourses(
            baseURL: baseURL,
            token: trimmedToken
        )

        var assignments: [CanvasAssignment] = []

        for course in courses {
            assignments += try await fetchAssignments(
                courseID: course.id,
                baseURL: baseURL,
                token: trimmedToken
            )
        }

        let missing = try await fetchMissing(
            baseURL: baseURL,
            token: trimmedToken
        )

        return CanvasDashboard(
            user: user,
            courses: courses,
            assignments: assignments,
            missing: missing,
            syncedAt: Date()
        )
    }

    private func fetchUser(
        baseURL: URL,
        token: String
    ) async throws -> CanvasUser {
        let url = try makeURL(
            baseURL: baseURL,
            path: "/api/v1/users/self",
            query: []
        )

        let (data, _) = try await perform(
            url: url,
            token: token
        )

        return try CanvasParser.user(from: data)
    }

    private func fetchCourses(
        baseURL: URL,
        token: String
    ) async throws -> [CanvasCourse] {
        let rows = try await pages(
            baseURL: baseURL,
            path: "/api/v1/courses",
            query: [
                URLQueryItem(
                    name: "enrollment_state",
                    value: "active"
                ),
                URLQueryItem(
                    name: "include[]",
                    value: "total_scores"
                ),
                URLQueryItem(
                    name: "per_page",
                    value: "50"
                )
            ],
            token: token
        )

        return rows.compactMap(CanvasParser.course(from:))
    }

    private func fetchAssignments(
        courseID: Int,
        baseURL: URL,
        token: String
    ) async throws -> [CanvasAssignment] {
        let rows = try await pages(
            baseURL: baseURL,
            path: "/api/v1/courses/\(courseID)/assignments",
            query: [
                URLQueryItem(
                    name: "include[]",
                    value: "submission"
                ),
                URLQueryItem(
                    name: "order_by",
                    value: "due_at"
                ),
                URLQueryItem(
                    name: "per_page",
                    value: "100"
                )
            ],
            token: token
        )

        return rows.compactMap {
            CanvasParser.assignment(
                from: $0,
                courseID: courseID
            )
        }
    }

    private func fetchMissing(
        baseURL: URL,
        token: String
    ) async throws -> [CanvasAssignment] {
        let rows = try await pages(
            baseURL: baseURL,
            path: "/api/v1/users/self/missing_submissions",
            query: [
                URLQueryItem(
                    name: "filter[]",
                    value: "submittable"
                ),
                URLQueryItem(
                    name: "per_page",
                    value: "50"
                )
            ],
            token: token
        )

        return rows.compactMap { row in
            CanvasParser.assignment(
                from: row,
                courseID: CanvasParser.int(row["course_id"]) ?? 0,
                missing: true
            )
        }
    }

    private func pages(
        baseURL: URL,
        path: String,
        query: [URLQueryItem],
        token: String
    ) async throws -> [[String: Any]] {
        var nextURL: URL? = try makeURL(
            baseURL: baseURL,
            path: path,
            query: query
        )
        var rows: [[String: Any]] = []
        var pageCount = 0

        while let url = nextURL {
            pageCount += 1

            guard pageCount <= maximumPages else {
                throw CanvasError.malformedResponse
            }

            let (data, response) = try await perform(
                url: url,
                token: token
            )

            let parsed: Any

            do {
                parsed = try JSONSerialization.jsonObject(
                    with: data
                )
            } catch {
                throw CanvasError.notCanvas
            }

            guard let array = parsed as? [Any] else {
                throw CanvasError.notCanvas
            }

            for case let row as [String: Any] in array {
                rows.append(row)
            }

            nextURL = nil

            if let link = response.value(
                forHTTPHeaderField: "Link"
            ), let next = CanvasLinkHeader.nextURL(
                from: link,
                relativeTo: url
            ) {
                guard CanvasURLGuard.isSameOrigin(
                    next,
                    as: baseURL
                ) else {
                    throw CanvasError.untrustedPagination
                }

                nextURL = next
            }
        }

        return rows
    }

    private func makeURL(
        baseURL: URL,
        path: String,
        query: [URLQueryItem]
    ) throws -> URL {
        var components = URLComponents(
            url: baseURL,
            resolvingAgainstBaseURL: false
        )

        components?.path = path
        components?.queryItems = query.isEmpty ? nil : query

        guard let url = components?.url else {
            throw CanvasError.invalidBaseURL
        }

        return url
    }

    private func perform(
        url: URL,
        token: String
    ) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(
            "Bearer \(token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(
            "application/json",
            forHTTPHeaderField: "Accept"
        )

        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await session.data(
                for: request
            )
        } catch let error as URLError {
            throw CanvasErrorMapper.map(error)
        } catch {
            throw CanvasError.couldNotConnect
        }

        guard let http = response as? HTTPURLResponse else {
            throw CanvasError.malformedResponse
        }

        guard (200..<300).contains(http.statusCode) else {
            throw CanvasErrorMapper.map(status: http.statusCode)
        }

        return (data, http)
    }
}
