import XCTest
import SwiftData
@testable import FocusLockAI

final class FakeAIService: AIService {
    var requests: [AIRequest] = []

    var handler: (AIRequest) -> AsyncThrowingStream<String, Error>

    init(
        handler: @escaping (AIRequest) -> AsyncThrowingStream<String, Error> = {
            _ in TestStreams.fragments([])
        }
    ) {
        self.handler = handler
    }

    func stream(
        _ input: AIRequest
    ) -> AsyncThrowingStream<String, Error> {
        requests.append(input)
        return handler(input)
    }
}

enum TestStreams {
    static func fragments(
        _ values: [String]
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            for value in values {
                continuation.yield(value)
            }

            continuation.finish()
        }
    }

    static func failure(
        _ error: Error
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            continuation.finish(throwing: error)
        }
    }
}

/// A stream whose fragments are released explicitly by the test.
final class StreamGate {
    let stream: AsyncThrowingStream<String, Error>

    private let continuation:
        AsyncThrowingStream<String, Error>.Continuation

    init() {
        var captured:
            AsyncThrowingStream<String, Error>.Continuation?

        stream = AsyncThrowingStream { continuation in
            captured = continuation
        }

        continuation = captured!
    }

    func yield(_ text: String) {
        continuation.yield(text)
    }

    func finish() {
        continuation.finish()
    }

    func fail(_ error: Error) {
        continuation.finish(throwing: error)
    }
}

final class PresentationProbe {
    var count = 0
    var error: Error?
}

@MainActor
func makeTestContainer() throws -> ModelContainer {
    let schema = Schema([
        StudySession.self,
        StudyNote.self,
        Flashcard.self,
        WorkSubmission.self
    ])

    let configuration = ModelConfiguration(
        schema: schema,
        isStoredInMemoryOnly: true
    )

    return try ModelContainer(
        for: schema,
        configurations: [configuration]
    )
}

@MainActor
func makeTestContext() throws -> ModelContext {
    let context = ModelContext(try makeTestContainer())
    context.autosaveEnabled = false
    return context
}

func makeTestPreferences() -> AppPreferences {
    let suite = "FocusLockAITests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return AppPreferences(defaults: defaults)
}

@MainActor
func makeTestStore(
    fake: FakeAIService = FakeAIService(),
    preferences: AppPreferences = makeTestPreferences(),
    library: LibraryStore? = nil,
    credentialExists: @escaping @Sendable (String) async throws -> Bool = {
        _ in true
    },
    presentWorkspace: @escaping (StudyStore, ModelContext) throws -> Void = {
        _, _ in
    }
) -> StudyStore {
    StudyStore(
        aiService: fake,
        preferences: preferences,
        library: library ?? LibraryStore.inMemory(),
        credentialExists: credentialExists,
        presentWorkspace: presentWorkspace
    )
}

@MainActor
@discardableResult
func addTestDocuments(
    _ documents: [ImportedDocument],
    to store: StudyStore
) throws -> [LibraryDocument] {
    var inserted: [LibraryDocument] = []

    for document in documents {
        let outcome = try store.library.add(
            document: document
        )

        if case .inserted(let libraryDocument) = outcome {
            inserted.append(libraryDocument)
        }
    }

    return inserted
}

@MainActor
func waitUntil(
    _ description: String = "condition",
    timeout: TimeInterval = 3,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ condition: @escaping () -> Bool
) async {
    let deadline = Date().addingTimeInterval(timeout)

    while !condition() && Date() < deadline {
        try? await Task.sleep(nanoseconds: 5_000_000)
    }

    XCTAssertTrue(
        condition(),
        "Timed out waiting for \(description)",
        file: file,
        line: line
    )
}

@MainActor
struct StoreHarness {
    let store: StudyStore
    let fake: FakeAIService
    let context: ModelContext
    let container: ModelContainer
    let probe: PresentationProbe
    let preferences: AppPreferences
}

@MainActor
func makeStoreHarness(
    fake: FakeAIService = FakeAIService(),
    credentials: @escaping @Sendable (String) async throws -> Bool = {
        _ in true
    },
    probe: PresentationProbe = PresentationProbe(),
    preferences: AppPreferences = makeTestPreferences(),
    library: LibraryStore? = nil
) throws -> StoreHarness {
    let container = try makeTestContainer()
    let context = ModelContext(container)
    context.autosaveEnabled = false

    let store = StudyStore(
        aiService: fake,
        preferences: preferences,
        library: library ?? LibraryStore.inMemory(),
        credentialExists: credentials,
        presentWorkspace: { _, _ in
            probe.count += 1

            if let error = probe.error {
                throw error
            }
        }
    )

    return StoreHarness(
        store: store,
        fake: fake,
        context: context,
        container: container,
        probe: probe,
        preferences: preferences
    )
}

@MainActor
func fetchAll<T: PersistentModel>(
    _ type: T.Type,
    in context: ModelContext
) throws -> [T] {
    try context.fetch(FetchDescriptor<T>())
}

@MainActor
func assertBegin(
    _ expected: Bool,
    store: StudyStore,
    context: ModelContext,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    let result = await store.begin(context: context)
    XCTAssertEqual(result, expected, file: file, line: line)
}

func assertAIError(
    _ expression: @autoclosure () throws -> some Any,
    equals expected: AIError,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    do {
        _ = try expression()
        XCTFail("Expected \(expected), but no error was thrown", file: file, line: line)
    } catch let error as AIError {
        XCTAssertEqual(error, expected, file: file, line: line)
    } catch {
        XCTFail("Expected \(expected), got \(error)", file: file, line: line)
    }
}
