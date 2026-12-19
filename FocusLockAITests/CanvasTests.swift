import XCTest
@testable import FocusLockAI

// MARK: - URLProtocol stub

private struct StubResponse {
    let status: Int
    let headers: [String: String]
    let body: Data

    init(
        status: Int = 200,
        headers: [String: String] = ["Content-Type": "application/json"],
        body: Data = Data()
    ) {
        self.status = status
        self.headers = headers
        self.body = body
    }
}

private final class CanvasStubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> StubResponse)?
    nonisolated(unsafe) static var requests: [URLRequest] = []

    static func reset() {
        handler = nil
        requests = []
    }

    override class func canInit(
        with request: URLRequest
    ) -> Bool {
        true
    }

    override class func canonicalRequest(
        for request: URLRequest
    ) -> URLRequest {
        request
    }

    override func startLoading() {
        CanvasStubURLProtocol.requests.append(request)

        guard let handler = CanvasStubURLProtocol.handler else {
            client?.urlProtocol(
                self,
                didFailWithError: URLError(.badServerResponse)
            )
            return
        }

        do {
            let stub = try handler(request)
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: stub.status,
                httpVersion: "HTTP/1.1",
                headerFields: stub.headers
            )!
            client?.urlProtocol(
                self,
                didReceive: response,
                cacheStoragePolicy: .notAllowed
            )
            client?.urlProtocol(self, didLoad: stub.body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private func jsonData(_ object: Any) -> Data {
    try! JSONSerialization.data(withJSONObject: object)
}

private func makeStubService() -> LiveCanvasService {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [CanvasStubURLProtocol.self]
    return LiveCanvasService(configuration: configuration)
}

// MARK: - Test doubles

private actor MemoryCanvasCredentials: CanvasCredentialStoring {
    private var token: String?

    init(token: String? = nil) {
        self.token = token
    }

    func readToken() async throws -> String? {
        token
    }

    func saveToken(_ token: String) async throws {
        self.token = token
    }

    func deleteToken() async throws {
        token = nil
    }

    func current() -> String? {
        token
    }
}

private enum SimulatedCredentialFailure: LocalizedError {
    case readFailed

    var errorDescription: String? {
        "Simulated Keychain failure"
    }
}

private actor FailingCanvasCredentials: CanvasCredentialStoring {
    func readToken() async throws -> String? {
        throw SimulatedCredentialFailure.readFailed
    }

    func saveToken(_ token: String) async throws {
        throw SimulatedCredentialFailure.readFailed
    }

    func deleteToken() async throws {
        throw SimulatedCredentialFailure.readFailed
    }
}

private final class FakeCanvasService: CanvasServicing, @unchecked Sendable {
    struct Call {
        let baseURL: URL
        let token: String
    }

    private(set) var calls: [Call] = []
    var handler: (URL, String) throws -> CanvasDashboard

    init(
        handler: @escaping (URL, String) throws -> CanvasDashboard = {
            _, _ in makeDashboard()
        }
    ) {
        self.handler = handler
    }

    func fetchDashboard(
        baseURL: URL,
        token: String
    ) async throws -> CanvasDashboard {
        calls.append(Call(baseURL: baseURL, token: token))
        return try handler(baseURL, token)
    }
}

private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

private func makeDashboard(
    name: String = "Maya Chen",
    courses: [CanvasCourse] = [],
    assignments: [CanvasAssignment] = [],
    missing: [CanvasAssignment] = [],
    syncedAt: Date = fixedNow
) -> CanvasDashboard {
    CanvasDashboard(
        user: CanvasUser(name: name),
        courses: courses,
        assignments: assignments,
        missing: missing,
        syncedAt: syncedAt
    )
}

private func makeAssignment(
    id: Int = 1,
    courseID: Int = 101,
    name: String = "Problem Set 1",
    dueAt: Date? = fixedNow.addingTimeInterval(86_400),
    pointsPossible: Double? = 20,
    workflowState: String = "unsubmitted",
    hasSubmittedAt: Bool = false,
    isMissing: Bool = false
) -> CanvasAssignment {
    CanvasAssignment(
        assignmentID: id,
        courseID: courseID,
        name: name,
        dueAt: dueAt,
        pointsPossible: pointsPossible,
        score: nil,
        workflowState: workflowState,
        hasSubmittedAt: hasSubmittedAt,
        isMissing: isMissing,
        isLate: false,
        htmlURL: URL(string: "https://school.instructure.com/courses/101/assignments/\(id)")
    )
}

private func makeTempCache() -> CanvasSnapshotCache {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(
            "FocusLockAITests-\(UUID().uuidString)",
            isDirectory: true
        )
    return CanvasSnapshotCache(
        fileURL: directory.appendingPathComponent("canvas-dashboard.json")
    )
}

// MARK: - Configuration

final class CanvasConfigurationTests: XCTestCase {
    func testNormalizedBaseURL() {
        XCTAssertEqual(
            CanvasConfiguration.normalizedBaseURL(
                from: "yourschool.instructure.com"
            )?.absoluteString,
            "https://yourschool.instructure.com"
        )
        XCTAssertEqual(
            CanvasConfiguration.normalizedBaseURL(
                from: "  https://yourschool.instructure.com/login  "
            )?.absoluteString,
            "https://yourschool.instructure.com"
        )
        XCTAssertEqual(
            CanvasConfiguration.normalizedBaseURL(
                from: "School.Example.edu:8443/courses"
            )?.absoluteString,
            "https://school.example.edu:8443"
        )
        XCTAssertEqual(
            CanvasConfiguration.normalizedBaseURL(
                from: "http://localhost:8080/path"
            )?.absoluteString,
            "http://localhost:8080"
        )
        XCTAssertEqual(
            CanvasConfiguration.normalizedBaseURL(
                from: "https://canvas.school.edu/"
            )?.absoluteString,
            "https://canvas.school.edu"
        )
    }

    func testNormalizedBaseURLRejectsInvalidInputs() {
        let invalid = [
            "",
            "   ",
            "http://school.example.edu",
            "ftp://school.example.edu",
            "https://school",
            "https://school..example.edu",
            "https://.school.edu",
            "https://school.edu.",
            "https://",
            "https://user@school.edu",
            "https://user:pass@school.edu",
            "https://school.edu?x=1",
            "https://school.edu#fragment",
            "https://school edu.com",
            "https://school.edu:99999",
            "https://school_edu.com",
            String(repeating: "a", count: 201)
        ]

        for input in invalid {
            XCTAssertNil(
                CanvasConfiguration.normalizedBaseURL(from: input),
                "Expected \(input) to be rejected"
            )
        }
    }

    func testSameOrigin() throws {
        let base = try XCTUnwrap(
            URL(string: "https://school.instructure.com")
        )

        XCTAssertTrue(
            CanvasURLGuard.isSameOrigin(
                URL(string: "https://school.instructure.com:443/api/v1/courses?page=2")!,
                as: base
            )
        )
        XCTAssertFalse(
            CanvasURLGuard.isSameOrigin(
                URL(string: "https://other.instructure.com/api/v1/courses")!,
                as: base
            )
        )
        XCTAssertFalse(
            CanvasURLGuard.isSameOrigin(
                URL(string: "http://school.instructure.com/api/v1/courses")!,
                as: base
            )
        )
        XCTAssertFalse(
            CanvasURLGuard.isSameOrigin(
                URL(string: "https://school.instructure.com:8443/api/v1/courses")!,
                as: base
            )
        )
    }

    func testLinkHeaderNext() throws {
        let base = try XCTUnwrap(
            URL(string: "https://school.instructure.com")
        )
        let header = "<https://school.instructure.com/api/v1/courses?page=2&per_page=50>; rel=\"next\", <https://school.instructure.com/api/v1/courses?page=4&per_page=50>; rel=\"last\""

        let next = try XCTUnwrap(
            CanvasLinkHeader.nextURL(
                from: header,
                relativeTo: base
            )
        )
        XCTAssertEqual(next.absoluteString, "https://school.instructure.com/api/v1/courses?page=2&per_page=50")

        XCTAssertNil(
            CanvasLinkHeader.nextURL(
                from: "<https://school.instructure.com/api/v1/courses?page=1>; rel=\"first\"",
                relativeTo: base
            )
        )
    }
}

// MARK: - Parsing

final class CanvasParserTests: XCTestCase {
    func testParsesUser() throws {
        let data = jsonData([
            "id": 42,
            "name": "Maya Chen",
            "short_name": "Maya"
        ])

        let user = try CanvasParser.user(from: data)
        XCTAssertEqual(user, CanvasUser(name: "Maya Chen"))

        let shortNameOnly = jsonData(["id": 42, "short_name": "Maya"])
        XCTAssertEqual(
            try CanvasParser.user(from: shortNameOnly),
            CanvasUser(name: "Maya")
        )
    }

    func testUserRejectsNonCanvasPayload() {
        let html = Data("<html><body>Login</body></html>".utf8)

        XCTAssertThrowsError(try CanvasParser.user(from: html)) { error in
            XCTAssertEqual(error as? CanvasError, .notCanvas)
        }

        let emptyObject = jsonData(["errors": ["unexpected"]])
        XCTAssertThrowsError(try CanvasParser.user(from: emptyObject)) { error in
            XCTAssertEqual(error as? CanvasError, .notCanvas)
        }
    }

    func testParsesCoursesAndGrades() throws {
        let data = jsonData([
            [
                "id": 101,
                "name": "Algebra II",
                "course_code": "MATH-201",
                "enrollments": [
                    [
                        "type": "student",
                        "computed_current_score": 92.5,
                        "computed_current_grade": "A"
                    ]
                ]
            ],
            [
                "id": 102,
                "name": "Chemistry",
                "course_code": "CHEM-110",
                "enrollments": [
                    [
                        "type": "student",
                        "computed_current_score": 88.2,
                        "computed_current_grade": NSNull()
                    ]
                ]
            ],
            [
                "id": 103,
                "name": "World History",
                "course_code": "HIST-100"
            ],
            [
                "name": "Missing id entry"
            ]
        ])

        let courses = try CanvasParser.courses(from: data)

        XCTAssertEqual(courses.count, 3)

        let algebra = courses[0]
        XCTAssertEqual(algebra.id, 101)
        XCTAssertEqual(algebra.name, "Algebra II")
        XCTAssertEqual(algebra.courseCode, "MATH-201")
        XCTAssertEqual(algebra.currentScore, 92.5)
        XCTAssertEqual(algebra.currentGrade, "A")
        XCTAssertEqual(algebra.gradeLabel, "A")

        let chemistry = courses[1]
        XCTAssertEqual(chemistry.currentScore, 88.2)
        XCTAssertNil(chemistry.currentGrade)
        XCTAssertEqual(chemistry.gradeLabel, "88.2%")

        let history = courses[2]
        XCTAssertNil(history.currentScore)
        XCTAssertNil(history.currentGrade)
        XCTAssertEqual(history.gradeLabel, "—")
        XCTAssertEqual(history.courseCode, "HIST-100")
    }

    func testCoursesRejectsNonArrayPayload() {
        let data = jsonData(["errors": ["unauthorized"]])

        XCTAssertThrowsError(try CanvasParser.courses(from: data)) { error in
            XCTAssertEqual(error as? CanvasError, .notCanvas)
        }
    }

    func testParsesAssignments() throws {
        let data = jsonData([
            [
                "id": 501,
                "name": "Problem Set 1",
                "due_at": "2026-09-01T23:59:00Z",
                "points_possible": 20,
                "html_url": "https://school.instructure.com/courses/101/assignments/501",
                "submission": [
                    "score": 18.5,
                    "workflow_state": "graded",
                    "submitted_at": "2026-08-30T12:00:00Z",
                    "missing": false,
                    "late": true
                ]
            ],
            [
                "id": 502,
                "name": "Lab Report",
                "due_at": "2026-09-02T23:59:00.500Z",
                "points_possible": 10,
                "submission": [
                    "workflow_state": "unsubmitted",
                    "missing": true
                ]
            ],
            [
                "id": 503,
                "name": "Reading Check",
                "due_at": NSNull(),
                "points_possible": NSNull(),
                "submission": [
                    "workflow_state": "unsubmitted",
                    "submitted_at": "2026-09-01T10:00:00Z"
                ]
            ],
            [
                "id": 504,
                "name": "Practice Quiz",
                "submission": [
                    "workflow_state": "submitted"
                ]
            ],
            [
                "id": 505,
                "name": "Excused Seminar",
                "submission": [
                    "workflow_state": "excused"
                ]
            ],
            [
                "name": "No id"
            ]
        ])

        let assignments = try CanvasParser.assignments(
            from: data,
            courseID: 101
        )

        XCTAssertEqual(assignments.count, 5)

        let graded = assignments[0]
        XCTAssertEqual(graded.assignmentID, 501)
        XCTAssertEqual(graded.courseID, 101)
        XCTAssertEqual(graded.name, "Problem Set 1")
        XCTAssertEqual(graded.id, "101-501")
        XCTAssertEqual(graded.pointsPossible, 20)
        XCTAssertEqual(graded.score, 18.5)
        XCTAssertEqual(graded.workflowState, "graded")
        XCTAssertTrue(graded.isGraded)
        XCTAssertTrue(graded.isSubmitted)
        XCTAssertTrue(graded.hasSubmittedAt)
        XCTAssertFalse(graded.isOutstanding)
        XCTAssertFalse(graded.isMissing)
        XCTAssertTrue(graded.isLate)
        XCTAssertEqual(
            graded.dueAt,
            CanvasDate.parse("2026-09-01T23:59:00Z")
        )
        XCTAssertEqual(
            graded.htmlURL?.absoluteString,
            "https://school.instructure.com/courses/101/assignments/501"
        )

        let missing = assignments[1]
        XCTAssertTrue(missing.isMissing)
        XCTAssertFalse(missing.isSubmitted)
        XCTAssertTrue(missing.isOutstanding)
        XCTAssertNotNil(
            CanvasDate.parse("2026-09-02T23:59:00.500Z")
        )
        XCTAssertEqual(
            missing.dueAt,
            CanvasDate.parse("2026-09-02T23:59:00.500Z")
        )

        let submittedAt = assignments[2]
        XCTAssertNil(submittedAt.dueAt)
        XCTAssertNil(submittedAt.pointsPossible)
        XCTAssertTrue(submittedAt.isSubmitted)
        XCTAssertTrue(submittedAt.hasSubmittedAt)

        let submittedState = assignments[3]
        XCTAssertTrue(submittedState.isSubmitted)
        XCTAssertFalse(submittedState.hasSubmittedAt)

        let excused = assignments[4]
        XCTAssertTrue(excused.isExcused)
        XCTAssertTrue(excused.isSubmitted)
        XCTAssertFalse(excused.isOutstanding)
    }

    func testParsesMissingSubmissions() throws {
        let data = jsonData([
            [
                "id": 601,
                "course_id": 101,
                "name": "Essay Draft",
                "due_at": "2026-08-15T23:59:00Z",
                "points_possible": 50,
                "submission": [
                    "workflow_state": "unsubmitted"
                ]
            ],
            [
                "id": 602,
                "name": "No course id",
                "submission": [
                    "workflow_state": "unsubmitted"
                ]
            ]
        ])

        let missing = try CanvasParser.missing(from: data)

        XCTAssertEqual(missing.count, 2)
        XCTAssertEqual(missing[0].assignmentID, 601)
        XCTAssertEqual(missing[0].courseID, 101)
        XCTAssertTrue(missing[0].isMissing)
        XCTAssertTrue(missing[0].isOutstanding)
        XCTAssertEqual(missing[1].courseID, 0)
        XCTAssertTrue(missing[1].isMissing)
    }

    func testMalformedJSONThrowsNotCanvas() {
        let data = Data("not json".utf8)

        XCTAssertThrowsError(try CanvasParser.courses(from: data)) { error in
            XCTAssertEqual(error as? CanvasError, .notCanvas)
        }
    }

    func testDashboardUpcomingAndMissingComputed() {
        let overdue = makeAssignment(
            id: 1,
            name: "Overdue",
            dueAt: fixedNow.addingTimeInterval(-3_600),
            isMissing: true
        )
        let later = makeAssignment(
            id: 2,
            name: "Later",
            dueAt: fixedNow.addingTimeInterval(172_800)
        )
        let sooner = makeAssignment(
            id: 3,
            name: "Sooner",
            dueAt: fixedNow.addingTimeInterval(3_600)
        )
        let submitted = makeAssignment(
            id: 4,
            name: "Submitted",
            dueAt: fixedNow.addingTimeInterval(1_800),
            workflowState: "submitted"
        )
        let excused = makeAssignment(
            id: 5,
            name: "Excused",
            dueAt: fixedNow.addingTimeInterval(1_800),
            workflowState: "excused"
        )
        let noDue = makeAssignment(
            id: 6,
            name: "No due date",
            dueAt: nil
        )

        let dashboard = makeDashboard(
            courses: [
                CanvasCourse(
                    id: 101,
                    name: "Algebra II",
                    courseCode: "MATH-201",
                    currentScore: 92.5,
                    currentGrade: "A"
                )
            ],
            assignments: [
                overdue,
                later,
                submitted,
                excused,
                noDue,
                sooner
            ],
            missing: [
                overdue,
                submitted,
                excused
            ]
        )

        let upcoming = dashboard.upcoming(
            from: fixedNow,
            limit: 5
        )
        XCTAssertEqual(upcoming.map(\.name), ["Sooner", "Later"])
        XCTAssertEqual(
            dashboard.upcoming(from: fixedNow, limit: 1).map(\.name),
            ["Sooner"]
        )

        XCTAssertEqual(dashboard.openMissing.map(\.name), ["Overdue"])
        XCTAssertEqual(
            dashboard.courseName(for: 101),
            "Algebra II"
        )
        XCTAssertEqual(
            dashboard.courseName(for: 999),
            "Course"
        )
    }

    func testDashboardCodableRoundTrip() throws {
        let dashboard = makeDashboard(
            courses: [
                CanvasCourse(
                    id: 101,
                    name: "Algebra II",
                    courseCode: "MATH-201",
                    currentScore: 92.5,
                    currentGrade: "A"
                )
            ],
            assignments: [makeAssignment()],
            missing: [makeAssignment(id: 2, isMissing: true)]
        )

        let data = try JSONEncoder().encode(dashboard)
        let decoded = try JSONDecoder().decode(
            CanvasDashboard.self,
            from: data
        )

        XCTAssertEqual(decoded, dashboard)
    }
}

// MARK: - Errors

final class CanvasErrorTests: XCTestCase {
    func testHTTPStatusMapping() {
        XCTAssertEqual(CanvasErrorMapper.map(status: 401), .unauthorized)
        XCTAssertEqual(CanvasErrorMapper.map(status: 403), .accessDisabled)
        XCTAssertEqual(CanvasErrorMapper.map(status: 404), .notFound)
        XCTAssertEqual(CanvasErrorMapper.map(status: 429), .rateLimited)
        XCTAssertEqual(CanvasErrorMapper.map(status: 500), .server(500))
        XCTAssertEqual(CanvasErrorMapper.map(status: 302), .unexpectedRedirect)
        XCTAssertEqual(
            CanvasErrorMapper.map(status: 418),
            .unexpectedStatus(418)
        )
    }

    func testURLErrorMapping() {
        XCTAssertEqual(
            CanvasErrorMapper.map(URLError(.timedOut)),
            .timedOut
        )
        XCTAssertEqual(
            CanvasErrorMapper.map(URLError(.notConnectedToInternet)),
            .networkUnavailable
        )
        XCTAssertEqual(
            CanvasErrorMapper.map(URLError(.cannotFindHost)),
            .networkUnavailable
        )
        XCTAssertEqual(
            CanvasErrorMapper.map(URLError(.cancelled)),
            .couldNotConnect
        )
    }

    func testErrorMessagesAreFriendlyAndSecretFree() {
        for error in [
            CanvasError.unauthorized,
            .accessDisabled,
            .rateLimited,
            .server(503),
            .notCanvas,
            .networkUnavailable
        ] as [CanvasError] {
            let message = error.errorDescription ?? ""
            XCTAssertFalse(message.isEmpty)
            XCTAssertFalse(message.contains("Bearer"))
        }
    }
}

// MARK: - Live service over URLProtocol

final class LiveCanvasServiceTests: XCTestCase {
    override func setUp() {
        super.setUp()
        CanvasStubURLProtocol.reset()
    }

    override func tearDown() {
        CanvasStubURLProtocol.reset()
        super.tearDown()
    }

    func testFetchDashboardUsesReadOnlyAuthenticatedGets() async throws {
        CanvasStubURLProtocol.handler = { request in
            switch request.url?.path {
            case "/api/v1/users/self":
                return StubResponse(body: jsonData(["id": 7, "name": "Maya Chen"]))

            case "/api/v1/courses":
                return StubResponse(body: jsonData([[
                    "id": 101,
                    "name": "Algebra II",
                    "course_code": "MATH-201",
                    "enrollments": [[
                        "type": "student",
                        "computed_current_score": 92.5,
                        "computed_current_grade": "A"
                    ]]
                ]]))

            case "/api/v1/courses/101/assignments":
                return StubResponse(body: jsonData([[
                    "id": 501,
                    "name": "Problem Set 1",
                    "due_at": "2026-09-01T23:59:00Z",
                    "points_possible": 20,
                    "submission": [
                        "workflow_state": "unsubmitted",
                        "missing": true
                    ]
                ]]))

            case "/api/v1/users/self/missing_submissions":
                return StubResponse(body: jsonData([[
                    "id": 501,
                    "course_id": 101,
                    "name": "Problem Set 1",
                    "submission": ["workflow_state": "unsubmitted"]
                ]]))

            default:
                return StubResponse(status: 404, body: jsonData(["errors": ["not found"]]))
            }
        }

        let service = makeStubService()
        let baseURL = try XCTUnwrap(
            URL(string: "https://school.instructure.com")
        )

        let dashboard = try await service.fetchDashboard(
            baseURL: baseURL,
            token: "secret-token"
        )

        XCTAssertEqual(dashboard.user.name, "Maya Chen")
        XCTAssertEqual(dashboard.courses.count, 1)
        XCTAssertEqual(dashboard.courses.first?.currentGrade, "A")
        XCTAssertEqual(dashboard.assignments.count, 1)
        XCTAssertEqual(dashboard.openMissing.count, 1)
        XCTAssertEqual(dashboard.missing.first?.name, "Problem Set 1")

        let requests = CanvasStubURLProtocol.requests
        XCTAssertEqual(requests.count, 4)

        for request in requests {
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(
                request.value(forHTTPHeaderField: "Authorization"),
                "Bearer secret-token"
            )
            XCTAssertEqual(
                request.value(forHTTPHeaderField: "Accept"),
                "application/json"
            )
            XCTAssertEqual(request.url?.host, "school.instructure.com")
            XCTAssertFalse(
                request.url?.absoluteString.contains("secret-token") == true
            )
        }

        let coursesRequest = try XCTUnwrap(
            requests.first(where: { $0.url?.path == "/api/v1/courses" })
        )
        let courseQuery = URLComponents(
            url: try XCTUnwrap(coursesRequest.url),
            resolvingAgainstBaseURL: false
        )?.queryItems ?? []

        XCTAssertTrue(courseQuery.contains(URLQueryItem(name: "enrollment_state", value: "active")))
        XCTAssertTrue(courseQuery.contains(URLQueryItem(name: "include[]", value: "total_scores")))
        XCTAssertTrue(courseQuery.contains(URLQueryItem(name: "per_page", value: "50")))

        let assignmentsRequest = try XCTUnwrap(
            requests.first(where: { $0.url?.path == "/api/v1/courses/101/assignments" })
        )
        let assignmentQuery = URLComponents(
            url: try XCTUnwrap(assignmentsRequest.url),
            resolvingAgainstBaseURL: false
        )?.queryItems ?? []

        XCTAssertTrue(assignmentQuery.contains(URLQueryItem(name: "include[]", value: "submission")))
        XCTAssertTrue(assignmentQuery.contains(URLQueryItem(name: "order_by", value: "due_at")))
        XCTAssertTrue(assignmentQuery.contains(URLQueryItem(name: "per_page", value: "100")))
    }

    func testPaginationFollowsSameOriginNextLink() async throws {
        CanvasStubURLProtocol.handler = { request in
            switch request.url?.path {
            case "/api/v1/users/self":
                return StubResponse(body: jsonData(["id": 7, "name": "Maya Chen"]))

            case "/api/v1/courses":
                let components = URLComponents(
                    url: request.url!,
                    resolvingAgainstBaseURL: false
                )
                let page = components?.queryItems?.first(where: { $0.name == "page" })?.value

                if page == "2" {
                    return StubResponse(body: jsonData([[
                        "id": 102,
                        "name": "Chemistry",
                        "course_code": "CHEM-110"
                    ]]))
                }

                return StubResponse(
                    headers: [
                        "Content-Type": "application/json",
                        "Link": "<https://school.instructure.com/api/v1/courses?page=2&per_page=50>; rel=\"next\", <https://school.instructure.com/api/v1/courses?page=2&per_page=50>; rel=\"last\""
                    ],
                    body: jsonData([[
                        "id": 101,
                        "name": "Algebra II",
                        "course_code": "MATH-201"
                    ]])
                )

            case "/api/v1/courses/101/assignments",
                 "/api/v1/courses/102/assignments":
                return StubResponse(body: jsonData([]))

            case "/api/v1/users/self/missing_submissions":
                return StubResponse(body: jsonData([]))

            default:
                return StubResponse(status: 404, body: jsonData([]))
            }
        }

        let service = makeStubService()
        let baseURL = try XCTUnwrap(
            URL(string: "https://school.instructure.com")
        )

        let dashboard = try await service.fetchDashboard(
            baseURL: baseURL,
            token: "token-1"
        )

        XCTAssertEqual(dashboard.courses.map(\.id), [101, 102])

        let courseRequests = CanvasStubURLProtocol.requests.filter {
            $0.url?.path == "/api/v1/courses"
        }
        XCTAssertEqual(courseRequests.count, 2)

        for request in courseRequests {
            XCTAssertEqual(
                request.value(forHTTPHeaderField: "Authorization"),
                "Bearer token-1"
            )
        }

        XCTAssertTrue(
            courseRequests.contains(where: {
                $0.url?.query?.contains("page=2") == true
            })
        )
    }

    func testPaginationRejectsCrossOriginNextLink() async throws {
        CanvasStubURLProtocol.handler = { request in
            switch request.url?.path {
            case "/api/v1/users/self":
                return StubResponse(body: jsonData(["id": 7, "name": "Maya Chen"]))

            case "/api/v1/courses":
                return StubResponse(
                    headers: [
                        "Content-Type": "application/json",
                        "Link": "<https://evil.example/api/v1/courses?page=2>; rel=\"next\""
                    ],
                    body: jsonData([[
                        "id": 101,
                        "name": "Algebra II",
                        "course_code": "MATH-201"
                    ]])
                )

            default:
                return StubResponse(status: 404, body: jsonData([]))
            }
        }

        let service = makeStubService()
        let baseURL = try XCTUnwrap(
            URL(string: "https://school.instructure.com")
        )

        do {
            _ = try await service.fetchDashboard(
                baseURL: baseURL,
                token: "token-1"
            )
            XCTFail("Expected cross-origin pagination to be rejected")
        } catch let error as CanvasError {
            XCTAssertEqual(error, .untrustedPagination)
        }

        XCTAssertEqual(CanvasStubURLProtocol.requests.count, 2)
        XCTAssertTrue(
            CanvasStubURLProtocol.requests.allSatisfy {
                $0.url?.host == "school.instructure.com"
            }
        )
    }

    func testServerErrorsMapToCanvasError() async throws {
        let cases: [(Int, CanvasError)] = [
            (401, .unauthorized),
            (403, .accessDisabled),
            (404, .notFound),
            (429, .rateLimited),
            (500, .server(500)),
            (302, .unexpectedRedirect),
            (418, .unexpectedStatus(418))
        ]

        for (status, expected) in cases {
            CanvasStubURLProtocol.reset()
            CanvasStubURLProtocol.handler = { _ in
                StubResponse(
                    status: status,
                    body: jsonData(["errors": ["nope"]])
                )
            }

            let service = makeStubService()
            let baseURL = try XCTUnwrap(
                URL(string: "https://school.instructure.com")
            )

            do {
                _ = try await service.fetchDashboard(
                    baseURL: baseURL,
                    token: "token-1"
                )
                XCTFail("Expected \(expected) for HTTP \(status)")
            } catch let error as CanvasError {
                XCTAssertEqual(error, expected, "HTTP \(status)")
            }
        }
    }

    func testRedirectResponseIsNotFollowed() async throws {
        CanvasStubURLProtocol.handler = { _ in
            StubResponse(
                status: 302,
                headers: [
                    "Location": "https://evil.example/steal",
                    "Content-Type": "text/html"
                ],
                body: Data()
            )
        }

        let service = makeStubService()
        let baseURL = try XCTUnwrap(
            URL(string: "https://school.instructure.com")
        )

        do {
            _ = try await service.fetchDashboard(
                baseURL: baseURL,
                token: "token-1"
            )
            XCTFail("Expected redirect to be blocked")
        } catch let error as CanvasError {
            XCTAssertEqual(error, .unexpectedRedirect)
        }

        XCTAssertEqual(CanvasStubURLProtocol.requests.count, 1)
        XCTAssertEqual(
            CanvasStubURLProtocol.requests.first?.url?.host,
            "school.instructure.com"
        )
    }

    func testTransportTimeoutMapsToTimedOut() async throws {
        CanvasStubURLProtocol.handler = { _ in
            throw URLError(.timedOut)
        }

        let service = makeStubService()
        let baseURL = try XCTUnwrap(
            URL(string: "https://school.instructure.com")
        )

        do {
            _ = try await service.fetchDashboard(
                baseURL: baseURL,
                token: "token-1"
            )
            XCTFail("Expected timeout")
        } catch let error as CanvasError {
            XCTAssertEqual(error, .timedOut)
        }
    }

    func testHTMLResponseMapsToNotCanvas() async throws {
        CanvasStubURLProtocol.handler = { _ in
            StubResponse(
                headers: ["Content-Type": "text/html"],
                body: Data("<html><body>Sign in</body></html>".utf8)
            )
        }

        let service = makeStubService()
        let baseURL = try XCTUnwrap(
            URL(string: "https://school.instructure.com")
        )

        do {
            _ = try await service.fetchDashboard(
                baseURL: baseURL,
                token: "token-1"
            )
            XCTFail("Expected notCanvas")
        } catch let error as CanvasError {
            XCTAssertEqual(error, .notCanvas)
        }
    }

    func testMissingTokenDoesNotStartRequest() async throws {
        let service = makeStubService()
        let baseURL = try XCTUnwrap(
            URL(string: "https://school.instructure.com")
        )

        do {
            _ = try await service.fetchDashboard(
                baseURL: baseURL,
                token: "   "
            )
            XCTFail("Expected missingToken")
        } catch let error as CanvasError {
            XCTAssertEqual(error, .missingToken)
        }

        XCTAssertTrue(CanvasStubURLProtocol.requests.isEmpty)
    }
}

// MARK: - Store

@MainActor
final class CanvasStoreTests: XCTestCase {
    func testSaveConnectionPersistsAfterSuccessAndCachesDashboard() async throws {
        let preferences = makeTestPreferences()
        let credentials = MemoryCanvasCredentials()
        let cache = makeTempCache()
        let service = FakeCanvasService { _, _ in
            makeDashboard(
                courses: [
                    CanvasCourse(
                        id: 101,
                        name: "Algebra II",
                        courseCode: "MATH-201",
                        currentScore: 92.5,
                        currentGrade: "A"
                    )
                ]
            )
        }
        let store = CanvasStore(
            service: service,
            preferences: preferences,
            credentials: credentials,
            cache: cache
        )

        await store.refreshCredentialState()
        XCTAssertFalse(store.isConnected)

        let connected = await store.saveConnection(
            baseURLText: "School.Example.edu/login",
            token: "  token-1  "
        )

        XCTAssertTrue(connected)
        XCTAssertEqual(service.calls.count, 1)
        XCTAssertEqual(
            service.calls.first?.baseURL.absoluteString,
            "https://school.example.edu"
        )
        XCTAssertEqual(service.calls.first?.token, "token-1")
        let savedToken = await credentials.current()
        XCTAssertEqual(savedToken, "token-1")
        XCTAssertEqual(
            preferences.loadCanvasBaseURL()?.absoluteString,
            "https://school.example.edu"
        )
        XCTAssertTrue(store.isConnected)
        XCTAssertTrue(store.isConfigured)
        XCTAssertEqual(store.dashboard?.user.name, "Maya Chen")
        XCTAssertEqual(
            store.statusMessage,
            "Connected as Maya Chen."
        )
        XCTAssertNil(store.errorMessage)
        XCTAssertNotNil(cache.load())

        let reloaded = CanvasStore(
            service: FakeCanvasService(),
            preferences: preferences,
            credentials: credentials,
            cache: cache
        )
        XCTAssertEqual(reloaded.dashboard?.user.name, "Maya Chen")
        await reloaded.refreshCredentialState()
        XCTAssertTrue(reloaded.isConnected)

        try? FileManager.default.removeItem(
            at: cache.fileURL.deletingLastPathComponent()
        )
    }

    func testSaveConnectionRejectsInvalidURLWithoutRequest() async {
        let preferences = makeTestPreferences()
        let credentials = MemoryCanvasCredentials()
        let service = FakeCanvasService()
        let store = CanvasStore(
            service: service,
            preferences: preferences,
            credentials: credentials,
            cache: nil
        )

        let connected = await store.saveConnection(
            baseURLText: "http://school.example.edu",
            token: "token-1"
        )

        XCTAssertFalse(connected)
        XCTAssertTrue(service.calls.isEmpty)
        XCTAssertEqual(
            store.errorMessage,
            CanvasError.invalidBaseURL.localizedDescription
        )
        let savedToken = await credentials.current()
        XCTAssertNil(savedToken)
        XCTAssertNil(preferences.loadCanvasBaseURL())
    }

    func testSaveConnectionRequiresTokenWhenNoneSaved() async {
        let preferences = makeTestPreferences()
        let credentials = MemoryCanvasCredentials()
        let service = FakeCanvasService()
        let store = CanvasStore(
            service: service,
            preferences: preferences,
            credentials: credentials,
            cache: nil
        )

        let connected = await store.saveConnection(
            baseURLText: "school.example.edu",
            token: "   "
        )

        XCTAssertFalse(connected)
        XCTAssertTrue(service.calls.isEmpty)
        XCTAssertEqual(
            store.errorMessage,
            CanvasError.missingToken.localizedDescription
        )
        XCTAssertNil(preferences.loadCanvasBaseURL())
    }

    func testFailedConnectionDoesNotPersistAnything() async {
        let preferences = makeTestPreferences()
        let credentials = MemoryCanvasCredentials()
        let service = FakeCanvasService { _, _ in
            throw CanvasError.unauthorized
        }
        let store = CanvasStore(
            service: service,
            preferences: preferences,
            credentials: credentials,
            cache: nil
        )

        let connected = await store.saveConnection(
            baseURLText: "school.example.edu",
            token: "bad-token"
        )

        XCTAssertFalse(connected)
        XCTAssertEqual(service.calls.count, 1)
        XCTAssertEqual(
            store.errorMessage,
            CanvasError.unauthorized.localizedDescription
        )
        let savedToken = await credentials.current()
        XCTAssertNil(savedToken)
        XCTAssertNil(preferences.loadCanvasBaseURL())
        XCTAssertFalse(store.isConnected)
        XCTAssertNil(store.dashboard)
    }

    func testReplacementConnectionWithBlankTokenUsesSavedToken() async {
        let preferences = makeTestPreferences()
        let credentials = MemoryCanvasCredentials(token: "existing-token")
        let service = FakeCanvasService()
        let store = CanvasStore(
            service: service,
            preferences: preferences,
            credentials: credentials,
            cache: nil
        )

        await store.refreshCredentialState()

        let connected = await store.saveConnection(
            baseURLText: "https://school.instructure.com",
            token: ""
        )

        XCTAssertTrue(connected)
        XCTAssertEqual(service.calls.first?.token, "existing-token")
        let savedToken = await credentials.current()
        XCTAssertEqual(savedToken, "existing-token")
        XCTAssertEqual(
            preferences.loadCanvasBaseURL()?.absoluteString,
            "https://school.instructure.com"
        )
    }

    func testSyncUpdatesDashboardAndCache() async throws {
        let preferences = makeTestPreferences()
        preferences.saveCanvasBaseURL(
            URL(string: "https://school.instructure.com")!
        )
        let credentials = MemoryCanvasCredentials(token: "saved-token")
        let cache = makeTempCache()
        let service = FakeCanvasService { _, _ in
            makeDashboard(
                name: "Synced Student",
                courses: [
                    CanvasCourse(
                        id: 101,
                        name: "Algebra II",
                        courseCode: "MATH-201",
                        currentScore: 92.5,
                        currentGrade: "A"
                    ),
                    CanvasCourse(
                        id: 102,
                        name: "Chemistry",
                        courseCode: "CHEM-110",
                        currentScore: nil,
                        currentGrade: nil
                    )
                ]
            )
        }
        let store = CanvasStore(
            service: service,
            preferences: preferences,
            credentials: credentials,
            cache: cache
        )

        await store.refreshCredentialState()
        XCTAssertTrue(store.isConnected)

        let synced = await store.sync()
        XCTAssertTrue(synced)
        XCTAssertEqual(service.calls.count, 1)
        XCTAssertEqual(
            service.calls.first?.baseURL.absoluteString,
            "https://school.instructure.com"
        )
        XCTAssertEqual(service.calls.first?.token, "saved-token")
        XCTAssertEqual(store.dashboard?.user.name, "Synced Student")
        XCTAssertEqual(store.statusMessage, "Synced 2 courses.")
        XCTAssertEqual(cache.load()?.user.name, "Synced Student")

        try? FileManager.default.removeItem(
            at: cache.fileURL.deletingLastPathComponent()
        )
    }

    func testSyncWithoutSavedTokenSurfacesError() async {
        let preferences = makeTestPreferences()
        preferences.saveCanvasBaseURL(
            URL(string: "https://school.instructure.com")!
        )
        let service = FakeCanvasService()
        let store = CanvasStore(
            service: service,
            preferences: preferences,
            credentials: MemoryCanvasCredentials(),
            cache: nil
        )

        let synced = await store.sync()

        XCTAssertFalse(synced)
        XCTAssertTrue(service.calls.isEmpty)
        XCTAssertFalse(store.isConfigured)
        XCTAssertEqual(
            store.errorMessage,
            "No Canvas token is saved. Connect Canvas again."
        )
    }

    func testSyncWithoutBaseURLSurfacesError() async {
        let preferences = makeTestPreferences()
        let service = FakeCanvasService()
        let store = CanvasStore(
            service: service,
            preferences: preferences,
            credentials: MemoryCanvasCredentials(token: "token"),
            cache: nil
        )

        let synced = await store.sync()

        XCTAssertFalse(synced)
        XCTAssertTrue(service.calls.isEmpty)
        XCTAssertEqual(
            store.errorMessage,
            CanvasError.invalidBaseURL.localizedDescription
        )
    }

    func testDisconnectClearsEverything() async {
        let preferences = makeTestPreferences()
        let credentials = MemoryCanvasCredentials(token: "token-1")
        let cache = makeTempCache()
        try? cache.save(makeDashboard())

        let store = CanvasStore(
            service: FakeCanvasService(),
            preferences: preferences,
            credentials: credentials,
            cache: cache
        )

        let connected = await store.saveConnection(
            baseURLText: "school.instructure.com",
            token: ""
        )
        XCTAssertTrue(connected)
        XCTAssertNotNil(cache.load())

        await store.disconnect()

        let remainingToken = await credentials.current()
        XCTAssertNil(remainingToken)
        XCTAssertNil(preferences.loadCanvasBaseURL())
        XCTAssertNil(store.dashboard)
        XCTAssertFalse(store.hasToken)
        XCTAssertFalse(store.isConfigured)
        XCTAssertFalse(store.isConnected)
        XCTAssertNil(store.errorMessage)
        XCTAssertNil(cache.load())
        XCTAssertEqual(store.statusMessage, "Canvas disconnected.")

        try? FileManager.default.removeItem(
            at: cache.fileURL.deletingLastPathComponent()
        )
    }

    func testRefreshCredentialStateReportsKeychainReadFailure() async {
        let store = CanvasStore(
            service: FakeCanvasService(),
            preferences: makeTestPreferences(),
            credentials: FailingCanvasCredentials(),
            cache: nil
        )

        await store.refreshCredentialState()

        XCTAssertFalse(store.hasToken)
        XCTAssertFalse(store.isConfigured)
        XCTAssertTrue(
            store.errorMessage?.contains("Simulated Keychain failure") == true
        )
    }

    func testCanvasPreferencesRoundTripAndRejectInvalidStoredValue() {
        let preferences = makeTestPreferences()

        XCTAssertNil(preferences.loadCanvasBaseURL())

        preferences.saveCanvasBaseURL(
            URL(string: "https://school.instructure.com")!
        )
        XCTAssertEqual(
            preferences.loadCanvasBaseURL()?.absoluteString,
            "https://school.instructure.com"
        )

        preferences.saveCanvasBaseURL(
            URL(string: "http://insecure.example.edu")!
        )
        XCTAssertNil(preferences.loadCanvasBaseURL())

        preferences.saveCanvasBaseURL(nil)
        XCTAssertNil(preferences.loadCanvasBaseURL())
    }
}
