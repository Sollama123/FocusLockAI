import XCTest
import Foundation
@testable import FocusLockAI

final class DocumentChunkerTests: XCTestCase {
    func testChunkerUsesSectionLocationsAndPartLabels() {
        let longPage = String(
            repeating: "cell ",
            count: 600
        )
        let document = ImportedDocument(
            title: "Biology",
            text: "ignored",
            sections: [
                ImportedSection(
                    location: "Page 2",
                    text: longPage
                ),
                ImportedSection(
                    location: "Page 3",
                    text: "Short page."
                )
            ]
        )

        let chunks = DocumentChunker.chunks(for: document)

        XCTAssertGreaterThan(
            chunks.filter { $0.location.hasPrefix("Page 2") }.count,
            1
        )
        XCTAssertEqual(chunks.first?.location, "Page 2, part 1")
        XCTAssertTrue(
            chunks.contains {
                $0.location == "Page 3"
                    && $0.text == "Short page."
            }
        )
        XCTAssertTrue(
            chunks.allSatisfy {
                !$0.text.isEmpty
                    && $0.text.count
                        <= DocumentChunker.maximumChunkCharacters
            }
        )
    }

    func testSplitPreservesShortTextAndSplitsLongParagraphs() {
        XCTAssertEqual(
            DocumentChunker.split(
                "  Hello world.  ",
                maxCharacters: 100,
                overlap: 20
            ),
            ["Hello world."]
        )
        XCTAssertTrue(
            DocumentChunker.split(
                "",
                maxCharacters: 100,
                overlap: 20
            ).isEmpty
        )
        XCTAssertTrue(
            DocumentChunker.split(
                "Some text",
                maxCharacters: 0,
                overlap: 20
            ).isEmpty
        )

        let long = (1...200)
            .map { "Sentence \($0)." }
            .joined(separator: " ")
        let pieces = DocumentChunker.split(
            long,
            maxCharacters: 100,
            overlap: 20
        )

        XCTAssertGreaterThan(pieces.count, 1)
        XCTAssertTrue(
            pieces.allSatisfy { $0.count <= 100 }
        )
        XCTAssertTrue(
            pieces.first?.contains("Sentence 1.") == true
        )
        XCTAssertTrue(
            pieces.last?.contains("Sentence 200.") == true
        )
    }

    func testSplitRespectsParagraphBoundariesAndOverlap() {
        let first = String(repeating: "alpha ", count: 16)
            .trimmingCharacters(in: .whitespaces)
        let second = String(repeating: "beta ", count: 16)
            .trimmingCharacters(in: .whitespaces)
        let text = first + "\n\n" + second

        let chunks = DocumentChunker.split(
            text,
            maxCharacters: 120,
            overlap: 20
        )

        XCTAssertEqual(chunks.count, 2)
        XCTAssertEqual(chunks[0], first)
        XCTAssertLessThanOrEqual(chunks[1].count, 120)
        XCTAssertTrue(chunks[1].hasSuffix(second))
        XCTAssertTrue(chunks[1].hasPrefix("alpha"))
    }
}

final class StudyRetrievalTests: XCTestCase {
    func testSearchTermsRemoveStopWordsAndDeduplicate() {
        XCTAssertEqual(
            StudyRetrieval.searchTerms(
                in: "Why is 2 + 2 = 4? Explain it."
            ),
            ["2", "4"]
        )
        XCTAssertEqual(
            StudyRetrieval.searchTerms(
                in: "What do my notes say?"
            ),
            []
        )
        XCTAssertEqual(
            StudyRetrieval.searchTerms(
                in: "Photosynthesis & cellular respiration"
            ),
            ["photosynthesis", "cellular", "respiration"]
        )
        XCTAssertEqual(
            StudyRetrieval.searchTerms(
                in: "a b x y z"
            ),
            []
        )
        XCTAssertEqual(
            StudyRetrieval.searchTerms(
                in: "cell cell mitosis",
                limit: 1
            ),
            ["cell"]
        )
        XCTAssertTrue(
            StudyRetrieval.searchTerms(
                in: "cell",
                limit: 0
            ).isEmpty
        )
    }

    func testFTSQueryQuotesEveryTerm() {
        XCTAssertNil(StudyRetrieval.ftsQuery(from: []))
        XCTAssertEqual(
            StudyRetrieval.ftsQuery(
                from: ["cells", "bad\"term", "OR"]
            ),
            "\"cells\" OR \"bad\"\"term\" OR \"OR\""
        )
        XCTAssertEqual(
            StudyRetrieval.ftsQuery(
                for: "Cells divide!"
            ),
            "\"cells\" OR \"divide\""
        )
    }

    func testFormatIncludesSourceCitationsAndHonorsBudget() {
        let excerpts = [
            StudyExcerpt(
                title: "Biology",
                location: "Page 2",
                text: "Cells divide.",
                score: 0
            ),
            StudyExcerpt(
                title: "Chemistry",
                location: "Slide 4",
                text: "Atoms bond.",
                score: 0
            )
        ]

        let formatted = StudyRetrieval.format(excerpts: excerpts)

        XCTAssertTrue(formatted.contains("# Biology"))
        XCTAssertTrue(
            formatted.contains("[Source: Biology, Page 2]")
        )
        XCTAssertTrue(formatted.contains("Cells divide."))
        XCTAssertTrue(formatted.contains("\n\n---\n\n"))
        XCTAssertTrue(
            formatted.contains("[Source: Chemistry, Slide 4]")
        )

        let capped = StudyRetrieval.format(
            excerpts: excerpts,
            maxCharacters: formatted.count - 1
        )

        XCTAssertLessThanOrEqual(
            capped.count,
            formatted.count - 1
        )
        XCTAssertTrue(capped.contains("# Biology"))
        XCTAssertFalse(capped.contains("# Chemistry"))

        let fallback = StudyRetrieval.format(
            excerpts: [
                StudyExcerpt(
                    title: "  ",
                    location: "",
                    text: "Text.",
                    score: 0
                )
            ]
        )

        XCTAssertTrue(fallback.contains("# Study Material"))
        XCTAssertTrue(
            fallback.contains(
                "[Source: Study Material, Document]"
            )
        )
        XCTAssertEqual(
            StudyRetrieval.format(
                excerpts: excerpts,
                maxCharacters: 0
            ),
            ""
        )
    }

    func testPersonalNoteRetrievalRanksAndFallsBack() {
        let chunks = [
            PersonalNoteChunk(
                location: "Part 1",
                text: "Cells divide."
            ),
            PersonalNoteChunk(
                location: "Part 2",
                text: "Cells divide by mitosis. Mitosis matters."
            )
        ]

        let ranked = PersonalNoteRetrieval.excerpts(
            from: chunks,
            query: "Explain mitosis",
            limit: 1
        )

        XCTAssertEqual(ranked.count, 1)
        XCTAssertEqual(ranked[0].title, "Personal Notes")
        XCTAssertEqual(ranked[0].location, "Part 2")
        XCTAssertGreaterThan(ranked[0].score, 0)

        let fallback = PersonalNoteRetrieval.excerpts(
            from: chunks,
            query: "completely unrelated words",
            limit: 5
        )

        XCTAssertEqual(fallback.count, 2)
        XCTAssertEqual(fallback[0].location, "Part 1")

        let noFallback = PersonalNoteRetrieval.excerpts(
            from: chunks,
            query: "completely unrelated words",
            limit: 5,
            fallbackToOverview: false
        )

        XCTAssertTrue(noFallback.isEmpty)

        let notes = (1...50)
            .map {
                "Paragraph \($0): "
                    + String(
                        repeating: "something ",
                        count: 25
                    )
            }
            .joined(separator: "\n\n")
        let noteChunks = PersonalNoteRetrieval.chunks(
            from: notes
        )

        XCTAssertGreaterThan(noteChunks.count, 1)

        let budgeted = PersonalNoteRetrieval.excerpts(
            from: noteChunks,
            query: "What do my notes say?",
            limit: 2,
            maxCharacters: 1_000
        )

        XCTAssertLessThanOrEqual(budgeted.count, 2)
        XCTAssertLessThanOrEqual(
            budgeted.reduce(0) { $0 + $1.text.count },
            1_000
        )
    }
}

@MainActor
private func makeTemporaryLibraryURL() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(
            "FocusLockLibraryTests-\(UUID().uuidString)",
            isDirectory: true
        )
        .appendingPathComponent("library.sqlite")
}

@MainActor
private func cleanUpLibrary(
    _ databaseURL: URL
) {
    try? FileManager.default.removeItem(
        at: databaseURL.deletingLastPathComponent()
    )
}

@MainActor
private func insertTestDocument(
    into store: LibraryStore,
    title: String,
    text: String,
    sections: [ImportedSection]? = nil,
    sourcePath: String? = nil
) throws -> LibraryDocument {
    let outcome = try store.add(
        document: ImportedDocument(
            title: title,
            text: text,
            sections: sections
        ),
        sourcePath: sourcePath
    )

    switch outcome {
    case .inserted(let document):
        return document

    case .duplicate:
        throw NSError(
            domain: "LibraryTests",
            code: 1,
            userInfo: [
                NSLocalizedDescriptionKey: "Unexpected duplicate document"
            ]
        )
    }
}

@MainActor
final class LibraryStoreTests: XCTestCase {
    func testLibraryPersistsAcrossInstancesAndReloadsMetadata() throws {
        let databaseURL = makeTemporaryLibraryURL()
        defer {
            cleanUpLibrary(databaseURL)
        }

        let first = LibraryStore(databaseURL: databaseURL)
        XCTAssertNil(first.loadError)
        XCTAssertTrue(first.documents.isEmpty)

        let biologyText = """
        Cells divide through mitosis.

        Mitosis makes identical cells.
        """
        let biology = try insertTestDocument(
            into: first,
            title: "Biology",
            text: biologyText,
            sections: [
                ImportedSection(
                    location: "Page 1",
                    text: "Cells divide through mitosis."
                ),
                ImportedSection(
                    location: "Page 2",
                    text: "Mitosis makes identical cells."
                )
            ],
            sourcePath: "/tmp/Biology.pdf"
        )

        XCTAssertGreaterThan(biology.id, 0)
        XCTAssertEqual(biology.title, "Biology")
        XCTAssertEqual(biology.sourcePath, "/tmp/Biology.pdf")
        XCTAssertEqual(biology.format, "PDF")
        XCTAssertEqual(biology.characterCount, biologyText.count)
        XCTAssertEqual(biology.chunkCount, 2)

        let chemistry = try insertTestDocument(
            into: first,
            title: "Chemistry",
            text: "Atoms form covalent bonds.",
            sourcePath: "/tmp/Chemistry.docx"
        )
        XCTAssertEqual(chemistry.format, "DOCX")
        XCTAssertEqual(chemistry.chunkCount, 1)

        let second = LibraryStore(databaseURL: databaseURL)
        XCTAssertNil(second.loadError)
        XCTAssertEqual(
            second.documents.map(\.title),
            ["Chemistry", "Biology"]
        )
        XCTAssertEqual(
            second.documents.first(where: { $0.title == "Biology" })?.chunkCount,
            2
        )

        let mitosis = try second.search(
            query: "identical",
            fallbackToOverview: false
        )
        XCTAssertEqual(mitosis.count, 1)
        XCTAssertEqual(mitosis[0].title, "Biology")
        XCTAssertEqual(mitosis[0].location, "Page 2")
        XCTAssertTrue(mitosis[0].text.contains("Mitosis makes identical cells."))

        let filtered = try second.search(
            query: "mitosis",
            documentIDs: [chemistry.id],
            fallbackToOverview: false
        )
        XCTAssertTrue(filtered.isEmpty)

        let allowed = try second.search(
            query: "mitosis",
            documentIDs: [biology.id],
            fallbackToOverview: false
        )
        XCTAssertEqual(allowed.first?.title, "Biology")

        try second.remove(id: biology.id)
        XCTAssertEqual(second.documents.map(\.title), ["Chemistry"])
        XCTAssertTrue(
            try second.search(
                query: "mitosis",
                fallbackToOverview: false
            ).isEmpty
        )

        let third = LibraryStore(databaseURL: databaseURL)
        XCTAssertEqual(third.documents.map(\.title), ["Chemistry"])
        XCTAssertFalse(
            try third.search(
                query: "covalent",
                fallbackToOverview: false
            ).isEmpty
        )
    }

    func testLibrarySkipsDuplicateContentAndAllowsReimportAfterRemoval() throws {
        let store = LibraryStore.inMemory()
        let original = try insertTestDocument(
            into: store,
            title: "notes.txt",
            text: "Cells divide.",
            sourcePath: "/tmp/notes.txt"
        )

        let duplicate = try store.add(
            document: ImportedDocument(
                title: "copy.txt",
                text: "Cells divide."
            ),
            sourcePath: "/tmp/copy.txt"
        )

        XCTAssertEqual(duplicate, .duplicate)
        XCTAssertEqual(store.documents.map(\.title), ["notes.txt"])

        try store.remove(id: original.id)
        XCTAssertTrue(store.documents.isEmpty)

        let replacement = try insertTestDocument(
            into: store,
            title: "copy.txt",
            text: "Cells divide.",
            sourcePath: "/tmp/copy.txt"
        )

        XCTAssertEqual(store.documents.map(\.title), ["copy.txt"])
        XCTAssertGreaterThan(replacement.id, original.id)
    }

    func testLibrarySearchRanksAndCapsResults() throws {
        let store = LibraryStore.inMemory()
        let sections = (1...8).map { index in
            ImportedSection(
                location: "Page \(index)",
                text: "Photosynthesis paragraph \(index) "
                    + String(
                        repeating: "detail ",
                        count: 40
                    )
            )
        }
        let text = sections.map(\.text).joined(separator: "\n\n")
        let biology = try insertTestDocument(
            into: store,
            title: "Biology",
            text: text,
            sections: sections
        )
        _ = try insertTestDocument(
            into: store,
            title: "Chemistry",
            text: "Atoms form covalent bonds.",
            sections: [
                ImportedSection(
                    location: "Slide 3",
                    text: "Atoms form covalent bonds."
                )
            ]
        )

        let limited = try store.search(
            query: "photosynthesis",
            limit: 2,
            maxCharacters: 5_000
        )
        XCTAssertEqual(limited.count, 2)
        XCTAssertTrue(
            limited.allSatisfy { $0.title == "Biology" }
        )

        let broad = try store.search(
            query: "photosynthesis",
            limit: 10,
            maxCharacters: 5_000
        )
        XCTAssertLessThanOrEqual(broad.count, biology.chunkCount)

        let tinyBudget = try store.search(
            query: "photosynthesis",
            limit: 10,
            maxCharacters: 10
        )
        XCTAssertTrue(tinyBudget.isEmpty)

        let emptyQuery = try store.search(
            query: "",
            limit: 2
        )
        XCTAssertEqual(
            emptyQuery.map(\.title),
            ["Chemistry", "Biology"]
        )
        XCTAssertEqual(emptyQuery.first?.location, "Slide 3")

        let noFallback = try store.search(
            query: "unmatchedterm",
            fallbackToOverview: false
        )
        XCTAssertTrue(noFallback.isEmpty)

        XCTAssertTrue(
            try store.search(
                query: "photosynthesis",
                documentIDs: []
            ).isEmpty
        )
        XCTAssertTrue(
            try store.search(
                query: "photosynthesis",
                limit: 0
            ).isEmpty
        )
        XCTAssertTrue(
            try store.search(
                query: "photosynthesis",
                maxCharacters: 0
            ).isEmpty
        )
    }

    func testLibrarySearchTreatsQueryAsDataAndSurvivesInjectionText() throws {
        let store = LibraryStore.inMemory()
        _ = try insertTestDocument(
            into: store,
            title: "Cells",
            text: "Cells divide by mitosis."
        )

        let hostile = #"cells" OR AND * (mitosis) : -- ; DROP TABLE chunks; --"#

        let hits = try store.search(
            query: hostile,
            fallbackToOverview: false
        )

        XCTAssertEqual(hits.first?.title, "Cells")
        XCTAssertEqual(store.documents.count, 1)
        XCTAssertFalse(
            try store.search(
                query: "mitosis",
                fallbackToOverview: false
            ).isEmpty
        )
    }

    func testLibraryReportsUnavailableDatabaseAndEmptyDocuments() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "FocusLockLibraryFailure-\(UUID().uuidString)",
                isDirectory: true
            )
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        let blocker = directory.appendingPathComponent("blocker")
        try Data("not a directory".utf8).write(to: blocker)

        let unavailable = LibraryStore(
            databaseURL: blocker.appendingPathComponent("library.sqlite")
        )

        XCTAssertNotNil(unavailable.loadError)
        XCTAssertTrue(unavailable.documents.isEmpty)

        XCTAssertThrowsError(
            try unavailable.add(
                document: ImportedDocument(
                    title: "Notes",
                    text: "Cells divide."
                )
            )
        ) { error in
            XCTAssertEqual(error as? LibraryError, .unavailable)
        }

        XCTAssertThrowsError(
            try unavailable.search(query: "cells")
        ) { error in
            XCTAssertEqual(error as? LibraryError, .unavailable)
        }

        let memory = LibraryStore.inMemory()

        XCTAssertThrowsError(
            try memory.add(
                document: ImportedDocument(
                    title: "Empty",
                    text: "   \n\n  "
                )
            )
        ) { error in
            XCTAssertEqual(error as? LibraryError, .emptyDocument)
        }

        XCTAssertTrue(memory.documents.isEmpty)
    }
}

@MainActor
final class LibraryStudyStoreTests: XCTestCase {
    func testImportFolderRecursesAndSkipsHiddenOrUnsupportedFiles() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "FocusLockFolderImport-\(UUID().uuidString)",
                isDirectory: true
            )
        let course = directory.appendingPathComponent(
            "Course",
            isDirectory: true
        )
        let nested = course.appendingPathComponent(
            "Week 2",
            isDirectory: true
        )
        try FileManager.default.createDirectory(
            at: nested,
            withIntermediateDirectories: true
        )
        defer {
            try? FileManager.default.removeItem(at: directory)
        }

        try "Cells divide.".write(
            to: course.appendingPathComponent("notes.txt"),
            atomically: true,
            encoding: .utf8
        )
        try "# Mitosis\n\nCells divide.".write(
            to: nested.appendingPathComponent("slides.md"),
            atomically: true,
            encoding: .utf8
        )
        try "hidden".write(
            to: course.appendingPathComponent(".hidden.txt"),
            atomically: true,
            encoding: .utf8
        )
        try Data([1, 2, 3]).write(
            to: course.appendingPathComponent("image.png")
        )

        let harness = try makeStoreHarness()
        let task = harness.store.importDocuments([course])
        await task.value

        XCTAssertFalse(harness.store.isImportingDocuments)
        XCTAssertNil(harness.store.importProgress)
        XCTAssertEqual(
            harness.store.library.documents.map(\.title).sorted(),
            ["notes.txt", "slides.md"]
        )
        XCTAssertEqual(
            harness.store.library.documents.first(where: {
                $0.title == "notes.txt"
            })?.format,
            "TXT"
        )
        XCTAssertTrue(
            harness.store.importFeedback?.contains("Imported 2 files.") == true
        )
        XCTAssertTrue(harness.store.hasNotes)

        let empty = directory.appendingPathComponent(
            "Empty",
            isDirectory: true
        )
        try FileManager.default.createDirectory(
            at: empty,
            withIntermediateDirectories: true
        )

        let emptyTask = harness.store.importDocuments([empty])
        await emptyTask.value

        XCTAssertEqual(
            harness.store.importFeedback,
            "No supported study files were found."
        )
        XCTAssertEqual(harness.store.library.documents.count, 2)
    }

    func testRetrievalSendsBoundedRelevantContextAndPersonalNotes() async throws {
        let harness = try makeStoreHarness()
        harness.fake.handler = { _ in
            TestStreams.fragments(
                ["Photosynthesis converts light energy."]
            )
        }

        try addTestDocuments(
            [
                ImportedDocument(
                    title: "Math",
                    text: "2 + 2 = 4"
                ),
                ImportedDocument(
                    title: "Biology",
                    text: "Photosynthesis converts light energy into chemical energy.",
                    sections: [
                        ImportedSection(
                            location: "Page 7",
                            text: "Photosynthesis converts light energy into chemical energy."
                        )
                    ]
                )
            ],
            to: harness.store
        )

        let filler = String(
            repeating: "lorem ipsum dolor sit amet consectetur ",
            count: 5_000
        )
        try addTestDocuments(
            [
                ImportedDocument(
                    title: "Reference Filler",
                    text: filler
                )
            ],
            to: harness.store
        )

        harness.store.pastedNotes =
            "My personal reminder: check the units."
        harness.store.durationMinutes = 25

        let preview = harness.store.previewSnapshot
        XCTAssertGreaterThan(preview.characterCount, 100_000)

        let started = await harness.store.begin(
            context: harness.context
        )
        XCTAssertTrue(started)

        harness.store.switchMode(.explain)
        harness.store.prompt = "What is photosynthesis?"
        harness.store.ask()

        await waitUntil("explain response") {
            !harness.store.isThinking
                && harness.store.response
                    == "Photosynthesis converts light energy."
        }

        let request = try XCTUnwrap(harness.fake.requests.first)

        XCTAssertLessThanOrEqual(
            request.referenceNotes.count,
            StudyRetrieval.maximumReferenceCharacters
        )
        XCTAssertTrue(
            request.referenceNotes.contains("# Biology")
        )
        XCTAssertTrue(
            request.referenceNotes.contains(
                "[Source: Biology, Page 7]"
            )
        )
        XCTAssertTrue(
            request.referenceNotes.contains(
                "Photosynthesis converts light energy"
            )
        )
        XCTAssertTrue(
            request.referenceNotes.contains("# Personal Notes")
        )
        XCTAssertTrue(
            request.referenceNotes.contains(
                "My personal reminder: check the units."
            )
        )
        XCTAssertFalse(
            request.referenceNotes.contains("# Reference Filler")
        )
        XCTAssertFalse(
            request.referenceNotes.contains("# Math")
        )
        XCTAssertLessThan(
            request.referenceNotes.count,
            filler.count
        )

        harness.store.finishSession(
            completed: false,
            focused: 0,
            context: harness.context
        )
    }

    func testTutorRequestWithOnlyPastedNotesStillIncludesNotes() async throws {
        let harness = try makeStoreHarness()
        harness.fake.handler = { _ in
            TestStreams.fragments(["Four."])
        }
        harness.store.pastedNotes =
            "Arithmetic note: two plus two equals four."
        harness.store.durationMinutes = 25

        let started = await harness.store.begin(
            context: harness.context
        )
        XCTAssertTrue(started)

        harness.store.switchMode(.explain)
        harness.store.prompt = "What is the capital of France?"
        harness.store.ask()

        await waitUntil("explain response") {
            !harness.store.isThinking
                && harness.store.response == "Four."
        }

        let request = try XCTUnwrap(harness.fake.requests.first)

        XCTAssertTrue(
            request.referenceNotes.contains("# Personal Notes")
        )
        XCTAssertTrue(
            request.referenceNotes.contains(
                "[Source: Personal Notes, Document]"
            )
        )
        XCTAssertTrue(
            request.referenceNotes.contains(
                "two plus two equals four"
            )
        )
        XCTAssertFalse(request.referenceNotes.isEmpty)

        harness.store.finishSession(
            completed: false,
            focused: 0,
            context: harness.context
        )
    }

    func testStudyStoreLoadsPersistedLibraryAfterRelaunch() throws {
        let databaseURL = makeTemporaryLibraryURL()
        defer {
            cleanUpLibrary(databaseURL)
        }

        let preferences = makeTestPreferences()
        let first = makeTestStore(
            preferences: preferences,
            library: LibraryStore(databaseURL: databaseURL)
        )

        try addTestDocuments(
            [
                ImportedDocument(
                    title: "Persistent Notes",
                    text: "Cells divide by mitosis."
                )
            ],
            to: first
        )

        XCTAssertTrue(first.hasNotes)

        let relaunched = makeTestStore(
            preferences: makeTestPreferences(),
            library: LibraryStore(databaseURL: databaseURL)
        )

        XCTAssertTrue(relaunched.hasNotes)
        XCTAssertEqual(
            relaunched.library.documents.first?.title,
            "Persistent Notes"
        )
        XCTAssertEqual(
            try relaunched.library.search(
                query: "mitosis",
                fallbackToOverview: false
            ).first?.title,
            "Persistent Notes"
        )
    }

    func testRemovingLibraryDocumentUpdatesAvailability() throws {
        let harness = try makeStoreHarness()
        XCTAssertFalse(harness.store.hasNotes)

        let inserted = try addTestDocuments(
            [
                ImportedDocument(
                    title: "Notes",
                    text: "Cells divide."
                )
            ],
            to: harness.store
        )

        XCTAssertTrue(harness.store.hasNotes)

        let document = try XCTUnwrap(inserted.first)
        harness.store.removeLibraryDocument(document.id)

        XCTAssertFalse(harness.store.hasNotes)
        XCTAssertTrue(harness.store.library.documents.isEmpty)
        XCTAssertNil(harness.store.errorMessage)
    }
}

final class LibraryStitchTests: XCTestCase {
    @MainActor
    func testStoredDocumentReadsBackWithoutRepeatedOverlap() throws {
        let text = (1...400)
            .map { "Sentence number \($0) is about cell biology." }
            .joined(separator: "\n")
        let library = LibraryStore.inMemory()

        guard case .inserted(let document) = try library.add(
            document: ImportedDocument(title: "Long", text: text)
        ) else {
            return XCTFail("not inserted")
        }

        XCTAssertGreaterThan(document.chunkCount, 1)
        let read = try library.text(documentID: document.id)
        let words = { (s: String) in s.split(whereSeparator: \.isWhitespace) }
        XCTAssertEqual(words(read), words(text))
    }
}
