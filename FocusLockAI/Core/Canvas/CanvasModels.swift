import Foundation

struct CanvasUser: Codable, Equatable, Sendable {
    let name: String
}

struct CanvasCourse: Codable, Equatable, Sendable, Identifiable {
    let id: Int
    let name: String
    let courseCode: String
    let currentScore: Double?
    let currentGrade: String?

    var gradeLabel: String {
        if let grade = currentGrade?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ), !grade.isEmpty {
            return grade
        }

        if let currentScore {
            return String(format: "%.1f%%", currentScore)
        }

        return "—"
    }
}

struct CanvasAssignment: Codable, Equatable, Sendable, Identifiable {
    let assignmentID: Int
    let courseID: Int
    let name: String
    let dueAt: Date?
    let pointsPossible: Double?
    let score: Double?
    let workflowState: String
    let hasSubmittedAt: Bool
    let isMissing: Bool
    let isLate: Bool
    let htmlURL: URL?

    var id: String {
        "\(courseID)-\(assignmentID)"
    }

    var isGraded: Bool {
        workflowState == "graded"
    }

    var isExcused: Bool {
        workflowState == "excused"
    }

    var isSubmitted: Bool {
        if hasSubmittedAt {
            return true
        }

        switch workflowState {
        case "submitted", "graded", "pending_review", "excused":
            return true
        default:
            return false
        }
    }

    var isOutstanding: Bool {
        !isSubmitted && !isExcused
    }
}

struct CanvasDashboard: Codable, Equatable, Sendable {
    let user: CanvasUser
    let courses: [CanvasCourse]
    let assignments: [CanvasAssignment]
    let missing: [CanvasAssignment]
    let syncedAt: Date

    /// Missing work that has not since been submitted or excused.
    var openMissing: [CanvasAssignment] {
        missing.filter {
            $0.isMissing && $0.isOutstanding
        }
    }

    func upcoming(
        from now: Date = Date(),
        limit: Int = 5
    ) -> [CanvasAssignment] {
        let sorted = assignments.filter { assignment in
            guard
                assignment.isOutstanding,
                let due = assignment.dueAt
            else {
                return false
            }

            return due >= now
        }
        .sorted { lhs, rhs in
            guard
                let leftDue = lhs.dueAt,
                let rightDue = rhs.dueAt
            else {
                return lhs.name < rhs.name
            }

            if leftDue != rightDue {
                return leftDue < rightDue
            }

            return lhs.id < rhs.id
        }

        return Array(sorted.prefix(limit))
    }

    func courseName(for courseID: Int) -> String {
        courses.first(where: { $0.id == courseID })?.name
            ?? "Course"
    }
}

enum CanvasConfiguration {
    static let tokenAccount = "canvas-token"

    /// Accepts a bare host, or a full Canvas URL, and keeps only scheme, host,
    /// and port. HTTPS is required except for localhost development servers.
    static func normalizedBaseURL(
        from input: String
    ) -> URL? {
        let trimmed = input.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard
            !trimmed.isEmpty,
            trimmed.count <= 200,
            !trimmed.contains(where: \.isWhitespace)
        else {
            return nil
        }

        let candidate = trimmed.contains("://")
            ? trimmed
            : "https://" + trimmed

        guard
            let components = URLComponents(string: candidate),
            let rawScheme = components.scheme?.lowercased(),
            let rawHost = components.host?.lowercased(),
            !rawHost.isEmpty,
            components.user == nil,
            components.password == nil,
            components.query == nil,
            components.fragment == nil
        else {
            return nil
        }

        let isLocal = rawHost == "localhost"
            || rawHost == "127.0.0.1"

        guard rawScheme == "https" || (isLocal && rawScheme == "http") else {
            return nil
        }

        let allowedHostCharacters = CharacterSet(
            charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-"
        )

        guard rawHost.unicodeScalars.allSatisfy({
            allowedHostCharacters.contains($0)
        }) else {
            return nil
        }

        if !isLocal {
            guard
                rawHost.contains("."),
                !rawHost.hasPrefix("."),
                !rawHost.hasSuffix("."),
                !rawHost.contains("..")
            else {
                return nil
            }
        }

        if let port = components.port {
            guard (1...65_535).contains(port) else {
                return nil
            }
        }

        var normalized = URLComponents()
        normalized.scheme = rawScheme
        normalized.host = rawHost
        normalized.port = components.port
        return normalized.url
    }
}

enum CanvasError: LocalizedError, Equatable {
    case invalidBaseURL
    case missingToken
    case notCanvas
    case unauthorized
    case accessDisabled
    case notFound
    case rateLimited
    case server(Int)
    case unexpectedStatus(Int)
    case unexpectedRedirect
    case untrustedPagination
    case malformedResponse
    case networkUnavailable
    case timedOut
    case couldNotConnect

    var errorDescription: String? {
        switch self {
        case .invalidBaseURL:
            return "Enter a valid Canvas address, for example yourschool.instructure.com."

        case .missingToken:
            return "Enter your Canvas API access token."

        case .notCanvas:
            return "That address did not answer like Canvas. Use your school's Canvas address, for example yourschool.instructure.com."

        case .unauthorized:
            return "Canvas rejected the token (HTTP 401). Create a new access token in Canvas and save it in FocusLock settings."

        case .accessDisabled:
            return "This Canvas account does not allow API access (HTTP 403). Your school may have disabled student tokens."

        case .notFound:
            return "Canvas could not find that resource (HTTP 404). Check the Canvas address."

        case .rateLimited:
            return "Canvas is rate-limiting requests. Wait a moment and sync again."

        case .server(let status):
            return "Canvas had a server error (HTTP \(status)). Try again shortly."

        case .unexpectedStatus(let status):
            return "Canvas returned an unexpected response (HTTP \(status))."

        case .unexpectedRedirect:
            return "Canvas returned an unexpected redirect. Check the Canvas address."

        case .untrustedPagination:
            return "Canvas returned a pagination link for another host, so FocusLock stopped for safety."

        case .malformedResponse:
            return "Canvas returned a response FocusLock could not read."

        case .networkUnavailable:
            return "Could not reach Canvas. Check your connection and Canvas address."

        case .timedOut:
            return "The Canvas request timed out. Try again."

        case .couldNotConnect:
            return "Could not connect to Canvas. Check your connection and Canvas address."
        }
    }
}

enum CanvasErrorMapper {
    static func map(status: Int) -> CanvasError {
        switch status {
        case 401:
            return .unauthorized

        case 403:
            return .accessDisabled

        case 404:
            return .notFound

        case 429:
            return .rateLimited

        case 300..<400:
            return .unexpectedRedirect

        case 500..<600:
            return .server(status)

        default:
            return .unexpectedStatus(status)
        }
    }

    static func map(_ error: URLError) -> CanvasError {
        switch error.code {
        case .timedOut:
            return .timedOut

        case .notConnectedToInternet,
             .networkConnectionLost,
             .cannotFindHost,
             .cannotConnectToHost,
             .dnsLookupFailed:
            return .networkUnavailable

        default:
            return .couldNotConnect
        }
    }
}

enum CanvasURLGuard {
    static func isSameOrigin(
        _ url: URL,
        as baseURL: URL
    ) -> Bool {
        guard
            url.scheme?.lowercased() == baseURL.scheme?.lowercased(),
            url.host?.lowercased() == baseURL.host?.lowercased()
        else {
            return false
        }

        return effectivePort(url) == effectivePort(baseURL)
    }

    private static func effectivePort(_ url: URL) -> Int? {
        if let port = url.port {
            return port
        }

        switch url.scheme?.lowercased() {
        case "https":
            return 443

        case "http":
            return 80

        default:
            return nil
        }
    }
}

enum CanvasLinkHeader {
    static func nextURL(
        from header: String,
        relativeTo baseURL: URL
    ) -> URL? {
        for part in header.split(separator: ",") {
            let segment = part.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            guard
                segment.contains("rel=\"next\""),
                let start = segment.firstIndex(of: "<"),
                let end = segment.firstIndex(of: ">"),
                start < end
            else {
                continue
            }

            let raw = String(
                segment[segment.index(after: start)..<end]
            )

            return URL(
                string: raw,
                relativeTo: baseURL
            )?.absoluteURL
        }

        return nil
    }
}

enum CanvasDate {
    static func parse(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else {
            return nil
        }

        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [
            .withInternetDateTime,
            .withFractionalSeconds
        ]

        if let date = fractional.date(from: raw) {
            return date
        }

        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: raw)
    }
}

enum CanvasParser {
    static func user(
        from data: Data
    ) throws -> CanvasUser {
        let root = try jsonObject(data)

        guard
            let dict = root as? [String: Any],
            int(dict["id"]) != nil
        else {
            throw CanvasError.notCanvas
        }

        return CanvasUser(
            name: string(dict["name"])
                ?? string(dict["short_name"])
                ?? "Canvas user"
        )
    }

    static func courses(
        from data: Data
    ) throws -> [CanvasCourse] {
        try rows(data).compactMap(course(from:))
    }

    static func assignments(
        from data: Data,
        courseID: Int
    ) throws -> [CanvasAssignment] {
        try rows(data).compactMap {
            assignment(from: $0, courseID: courseID)
        }
    }

    static func missing(
        from data: Data
    ) throws -> [CanvasAssignment] {
        try rows(data).compactMap { row in
            assignment(
                from: row,
                courseID: int(row["course_id"]) ?? 0,
                missing: true
            )
        }
    }

    static func course(
        from row: [String: Any]
    ) -> CanvasCourse? {
        guard
            let id = int(row["id"]),
            let name = string(row["name"])
        else {
            return nil
        }

        let enrollments = row["enrollments"] as? [[String: Any]] ?? []
        let enrollment = enrollments.first {
            string($0["type"]) == "student"
        } ?? enrollments.first

        return CanvasCourse(
            id: id,
            name: name,
            courseCode: string(row["course_code"]) ?? name,
            currentScore: double(
                enrollment?["computed_current_score"]
            ),
            currentGrade: string(
                enrollment?["computed_current_grade"]
            )
        )
    }

    static func assignment(
        from row: [String: Any],
        courseID: Int,
        missing: Bool = false
    ) -> CanvasAssignment? {
        guard let id = int(row["id"]) else {
            return nil
        }

        let submission = row["submission"] as? [String: Any]
        let state = string(submission?["workflow_state"])
            ?? "unsubmitted"

        return CanvasAssignment(
            assignmentID: id,
            courseID: courseID,
            name: string(row["name"]) ?? "Assignment",
            dueAt: CanvasDate.parse(string(row["due_at"])),
            pointsPossible: double(row["points_possible"]),
            score: double(submission?["score"]),
            workflowState: state,
            hasSubmittedAt: submission?["submitted_at"] is String,
            isMissing: missing
                || (bool(submission?["missing"]) ?? false),
            isLate: bool(submission?["late"]) ?? false,
            htmlURL: string(row["html_url"]).flatMap {
                URL(string: $0)
            }
        )
    }

    static func int(_ value: Any?) -> Int? {
        if let number = value as? NSNumber {
            return number.intValue
        }

        if let text = value as? String {
            return Int(text)
        }

        return nil
    }

    static func double(_ value: Any?) -> Double? {
        if let number = value as? NSNumber {
            return number.doubleValue
        }

        if let text = value as? String {
            return Double(text)
        }

        return nil
    }

    static func string(_ value: Any?) -> String? {
        value as? String
    }

    static func bool(_ value: Any?) -> Bool? {
        if let number = value as? NSNumber {
            return number.boolValue
        }

        if let flag = value as? Bool {
            return flag
        }

        return nil
    }

    private static func jsonObject(
        _ data: Data
    ) throws -> Any {
        do {
            return try JSONSerialization.jsonObject(with: data)
        } catch {
            throw CanvasError.notCanvas
        }
    }

    private static func rows(
        _ data: Data
    ) throws -> [[String: Any]] {
        let root = try jsonObject(data)

        guard let array = root as? [Any] else {
            throw CanvasError.notCanvas
        }

        return array.compactMap { $0 as? [String: Any] }
    }
}
