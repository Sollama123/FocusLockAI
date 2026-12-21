import Foundation
import Observation
import SQLite3
import CryptoKit

private let librarySQLiteTransient = unsafeBitCast(
    -1,
    to: sqlite3_destructor_type.self
)

@MainActor
@Observable
final class LibraryStore {
    @ObservationIgnored
    private var database: LibraryDatabase?

    private(set) var documents: [LibraryDocument] = []

    private(set) var loadError: String?

    nonisolated static func defaultDatabaseURL() -> URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent(
                    "Library/Application Support",
                    isDirectory: true
                )

        return base
            .appendingPathComponent(
                "FocusLockAI",
                isDirectory: true
            )
            .appendingPathComponent("study-library.sqlite")
    }

    convenience init(
        databaseURL: URL = LibraryStore.defaultDatabaseURL()
    ) {
        self.init(storage: .file(databaseURL))
    }

    static func inMemory() -> LibraryStore {
        LibraryStore(storage: .memory)
    }

    private init(
        storage: LibraryDatabase.Storage
    ) {
        do {
            let database = try LibraryDatabase(storage: storage)
            self.database = database
            documents = try database.fetchDocuments()
            loadError = nil
        } catch {
            database = nil
            documents = []
            loadError = error.localizedDescription
        }
    }

    @discardableResult
    func add(
        document: ImportedDocument,
        sourcePath: String? = nil
    ) throws -> LibraryInsertOutcome {
        guard let database else {
            throw LibraryError.unavailable
        }

        let title = document.title.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let safeTitle = title.isEmpty ? "Untitled" : title
        let contentHash = Self.contentHash(for: document.text)

        if try database.documentExists(hash: contentHash) {
            return .duplicate
        }

        let chunks = DocumentChunker.chunks(for: document)

        guard !chunks.isEmpty else {
            throw LibraryError.emptyDocument
        }

        let format = Self.formatLabel(for: sourcePath)
        let document = try database.insertDocument(
            title: safeTitle,
            sourcePath: sourcePath,
            format: format,
            contentHash: contentHash,
            characterCount: document.text.count,
            chunks: chunks,
            importedAt: Date()
        )

        documents = try database.fetchDocuments()
        return .inserted(document)
    }

    /// The full text of one document, for the reader.
    func text(documentID: Int64) throws -> String {
        guard let database else {
            throw LibraryError.unavailable
        }

        return Self.stitch(try database.chunkTexts(documentID: documentID))
    }

    /// Joins stored chunks, dropping the text each repeats from the one before.
    nonisolated static func stitch(_ chunks: [String]) -> String {
        var result = ""

        for chunk in chunks {
            let tail = String(result.suffix(DocumentChunker.overlapCharacters))
            var overlap = min(tail.count, chunk.count)

            while overlap >= 20, !tail.hasSuffix(chunk.prefix(overlap)) {
                overlap -= 1
            }

            if overlap >= 20 {
                result += chunk.dropFirst(overlap)
            } else {
                result += result.isEmpty ? chunk : "\n\n" + chunk
            }
        }

        return result
    }

    func remove(
        id: Int64
    ) throws {
        guard let database else {
            throw LibraryError.unavailable
        }

        try database.removeDocument(id: id)
        documents = try database.fetchDocuments()
    }

    func search(
        query: String,
        documentIDs: Set<Int64>? = nil,
        limit: Int = StudyRetrieval.maximumExcerptCount,
        maxCharacters: Int = StudyRetrieval.maximumReferenceCharacters,
        fallbackToOverview: Bool = true
    ) throws -> [StudyExcerpt] {
        guard let database else {
            throw LibraryError.unavailable
        }

        let safeLimit = min(max(0, limit), 20)

        guard safeLimit > 0, maxCharacters > 0 else {
            return []
        }

        if let documentIDs, documentIDs.isEmpty {
            return []
        }

        if let ftsQuery = StudyRetrieval.ftsQuery(for: query) {
            let hits = try database.searchHits(
                ftsQuery: ftsQuery,
                documentIDs: documentIDs,
                resultLimit: safeLimit,
                maxCharacters: maxCharacters
            )

            if !hits.isEmpty {
                return hits
            }
        }

        guard fallbackToOverview else {
            return []
        }

        return try database.overview(
            documentIDs: documentIDs,
            resultLimit: safeLimit,
            maxCharacters: maxCharacters
        )
    }

    private static func contentHash(
        for text: String
    ) -> String {
        let digest = SHA256.hash(
            data: Data(text.utf8)
        )

        return digest.map {
            String(format: "%02x", $0)
        }
        .joined()
    }

    private static func formatLabel(
        for sourcePath: String?
    ) -> String {
        guard
            let sourcePath,
            !sourcePath.isEmpty
        else {
            return "TEXT"
        }

        let ext = URL(fileURLWithPath: sourcePath)
            .pathExtension
            .uppercased()

        guard !ext.isEmpty, ext.count <= 8 else {
            return "TEXT"
        }

        return ext
    }
}

final class LibraryDatabase {
    enum Storage {
        case memory
        case file(URL)
    }

    private var handle: OpaquePointer?

    init(
        storage: Storage
    ) throws {
        let path: String

        switch storage {
        case .memory:
            path = ":memory:"

        case .file(let url):
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            path = url.path
        }

        var opened: OpaquePointer?
        let flags =
            SQLITE_OPEN_READWRITE
            | SQLITE_OPEN_CREATE
            | SQLITE_OPEN_FULLMUTEX
        let code = sqlite3_open_v2(
            path,
            &opened,
            flags,
            nil
        )

        guard code == SQLITE_OK, let opened else {
            let message = opened.map {
                String(cString: sqlite3_errmsg($0))
            } ?? "Could not open the library database."

            if let opened {
                sqlite3_close_v2(opened)
            }

            throw LibraryError.database(message)
        }

        handle = opened
        sqlite3_busy_timeout(opened, 3_000)
        try configureSchema()
    }

    deinit {
        if let handle {
            sqlite3_close_v2(handle)
        }
    }

    private func configureSchema() throws {
        try exec(
            """
            PRAGMA foreign_keys = ON;

            CREATE TABLE IF NOT EXISTS documents (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                title TEXT NOT NULL,
                source_path TEXT,
                format TEXT NOT NULL,
                content_hash TEXT NOT NULL UNIQUE,
                character_count INTEGER NOT NULL,
                chunk_count INTEGER NOT NULL,
                imported_at REAL NOT NULL
            );

            CREATE VIRTUAL TABLE IF NOT EXISTS chunks USING fts5(
                doc_id UNINDEXED,
                title,
                location UNINDEXED,
                text,
                tokenize='porter unicode61'
            );

            PRAGMA user_version = 1;
            """
        )
    }

    private func exec(
        _ sql: String
    ) throws {
        var errorPointer: UnsafeMutablePointer<CChar>?
        let code = sqlite3_exec(
            handle,
            sql,
            nil,
            nil,
            &errorPointer
        )

        guard code == SQLITE_OK else {
            let message = errorPointer.map {
                String(cString: $0)
            } ?? lastErrorMessage()

            if let errorPointer {
                sqlite3_free(errorPointer)
            }

            throw LibraryError.database(message)
        }
    }

    private func prepare(
        _ sql: String
    ) throws -> OpaquePointer {
        var statement: OpaquePointer?
        let code = sqlite3_prepare_v2(
            handle,
            sql,
            -1,
            &statement,
            nil
        )

        guard code == SQLITE_OK, let statement else {
            throw LibraryError.database(lastErrorMessage())
        }

        return statement
    }

    private func lastErrorMessage() -> String {
        guard let handle else {
            return "The library database is not open."
        }

        return String(cString: sqlite3_errmsg(handle))
    }

    private func bindText(
        _ value: String,
        at index: Int32,
        in statement: OpaquePointer
    ) {
        sqlite3_bind_text(
            statement,
            index,
            value,
            -1,
            librarySQLiteTransient
        )
    }

    private func columnText(
        _ statement: OpaquePointer,
        _ index: Int32
    ) -> String {
        guard
            let pointer = sqlite3_column_text(statement, index)
        else {
            return ""
        }

        return String(cString: pointer)
    }

    private func columnOptionalText(
        _ statement: OpaquePointer,
        _ index: Int32
    ) -> String? {
        guard
            sqlite3_column_type(statement, index) != SQLITE_NULL
        else {
            return nil
        }

        return columnText(statement, index)
    }

    func fetchDocuments() throws -> [LibraryDocument] {
        let statement = try prepare(
            """
            SELECT id, title, source_path, format,
                   character_count, chunk_count, imported_at
            FROM documents
            ORDER BY imported_at DESC, id DESC
            """
        )
        defer {
            sqlite3_finalize(statement)
        }

        var result: [LibraryDocument] = []

        while true {
            let code = sqlite3_step(statement)

            if code == SQLITE_DONE {
                break
            }

            guard code == SQLITE_ROW else {
                throw LibraryError.database(lastErrorMessage())
            }

            result.append(
                LibraryDocument(
                    id: sqlite3_column_int64(statement, 0),
                    title: columnText(statement, 1),
                    sourcePath: columnOptionalText(statement, 2),
                    format: columnText(statement, 3),
                    characterCount: Int(
                        sqlite3_column_int64(statement, 4)
                    ),
                    chunkCount: Int(
                        sqlite3_column_int64(statement, 5)
                    ),
                    importedAt: Date(
                        timeIntervalSince1970:
                            sqlite3_column_double(statement, 6)
                    )
                )
            )
        }

        return result
    }

    func documentExists(
        hash: String
    ) throws -> Bool {
        let statement = try prepare(
            "SELECT 1 FROM documents WHERE content_hash = ? LIMIT 1"
        )
        defer {
            sqlite3_finalize(statement)
        }

        bindText(hash, at: 1, in: statement)
        let code = sqlite3_step(statement)

        if code == SQLITE_ROW {
            return true
        }

        guard code == SQLITE_DONE else {
            throw LibraryError.database(lastErrorMessage())
        }

        return false
    }

    func insertDocument(
        title: String,
        sourcePath: String?,
        format: String,
        contentHash: String,
        characterCount: Int,
        chunks: [LibraryChunkDraft],
        importedAt: Date
    ) throws -> LibraryDocument {
        try exec("BEGIN IMMEDIATE")

        do {
            let documentStatement = try prepare(
                """
                INSERT INTO documents(
                    title, source_path, format, content_hash,
                    character_count, chunk_count, imported_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?)
                """
            )
            defer {
                sqlite3_finalize(documentStatement)
            }

            bindText(title, at: 1, in: documentStatement)

            if let sourcePath {
                bindText(sourcePath, at: 2, in: documentStatement)
            } else {
                sqlite3_bind_null(documentStatement, 2)
            }

            bindText(format, at: 3, in: documentStatement)
            bindText(contentHash, at: 4, in: documentStatement)
            sqlite3_bind_int64(
                documentStatement,
                5,
                Int64(characterCount)
            )
            sqlite3_bind_int64(
                documentStatement,
                6,
                Int64(chunks.count)
            )
            sqlite3_bind_double(
                documentStatement,
                7,
                importedAt.timeIntervalSince1970
            )

            guard sqlite3_step(documentStatement) == SQLITE_DONE else {
                throw LibraryError.database(lastErrorMessage())
            }

            let documentID = sqlite3_last_insert_rowid(handle)
            let chunkStatement = try prepare(
                """
                INSERT INTO chunks(doc_id, title, location, text)
                VALUES (?, ?, ?, ?)
                """
            )
            defer {
                sqlite3_finalize(chunkStatement)
            }

            for chunk in chunks {
                sqlite3_reset(chunkStatement)
                sqlite3_clear_bindings(chunkStatement)
                sqlite3_bind_int64(chunkStatement, 1, documentID)
                bindText(title, at: 2, in: chunkStatement)
                bindText(chunk.location, at: 3, in: chunkStatement)
                bindText(chunk.text, at: 4, in: chunkStatement)

                guard sqlite3_step(chunkStatement) == SQLITE_DONE else {
                    throw LibraryError.database(lastErrorMessage())
                }
            }

            try exec("COMMIT")

            return LibraryDocument(
                id: documentID,
                title: title,
                sourcePath: sourcePath,
                format: format,
                characterCount: characterCount,
                chunkCount: chunks.count,
                importedAt: importedAt
            )
        } catch {
            _ = try? exec("ROLLBACK")
            throw error
        }
    }

    func removeDocument(
        id: Int64
    ) throws {
        try exec("BEGIN IMMEDIATE")

        do {
            let chunkStatement = try prepare(
                "DELETE FROM chunks WHERE doc_id = ?"
            )
            defer {
                sqlite3_finalize(chunkStatement)
            }

            sqlite3_bind_int64(chunkStatement, 1, id)

            guard sqlite3_step(chunkStatement) == SQLITE_DONE else {
                throw LibraryError.database(lastErrorMessage())
            }

            let documentStatement = try prepare(
                "DELETE FROM documents WHERE id = ?"
            )
            defer {
                sqlite3_finalize(documentStatement)
            }

            sqlite3_bind_int64(documentStatement, 1, id)

            guard sqlite3_step(documentStatement) == SQLITE_DONE else {
                throw LibraryError.database(lastErrorMessage())
            }

            try exec("COMMIT")
        } catch {
            _ = try? exec("ROLLBACK")
            throw error
        }
    }

    func searchHits(
        ftsQuery: String,
        documentIDs: Set<Int64>?,
        resultLimit: Int,
        maxCharacters: Int
    ) throws -> [StudyExcerpt] {
        let sortedIDs = documentIDs?.sorted() ?? []
        var sql = """
            SELECT doc_id, title, location, text,
                   bm25(chunks, 0.0, 4.0, 0.0, 1.0) AS rank
            FROM chunks
            WHERE chunks MATCH ?
            """

        if !sortedIDs.isEmpty {
            sql += " AND doc_id IN (\(placeholders(sortedIDs.count)))"
        }

        sql += " ORDER BY rank ASC LIMIT ?"

        let statement = try prepare(sql)
        defer {
            sqlite3_finalize(statement)
        }

        bindText(ftsQuery, at: 1, in: statement)

        var parameter: Int32 = 2

        for id in sortedIDs {
            sqlite3_bind_int64(statement, parameter, id)
            parameter += 1
        }

        sqlite3_bind_int64(
            statement,
            parameter,
            Int64(max(1, resultLimit * 4))
        )

        return try collectExcerpts(
            from: statement,
            resultLimit: resultLimit,
            maxCharacters: maxCharacters,
            readScore: true
        )
    }

    func chunkTexts(documentID: Int64) throws -> [String] {
        let statement = try prepare(
            "SELECT text FROM chunks WHERE doc_id = ? ORDER BY rowid"
        )
        defer {
            sqlite3_finalize(statement)
        }

        sqlite3_bind_int64(statement, 1, documentID)

        var texts: [String] = []

        while sqlite3_step(statement) == SQLITE_ROW {
            texts.append(columnText(statement, 0))
        }

        return texts
    }

    func overview(
        documentIDs: Set<Int64>?,
        resultLimit: Int,
        maxCharacters: Int
    ) throws -> [StudyExcerpt] {
        let sortedIDs = documentIDs?.sorted() ?? []
        var sql = """
            SELECT doc_id, title, location, text
            FROM chunks
            WHERE rowid IN (
                SELECT MIN(rowid) FROM chunks GROUP BY doc_id
            )
            """

        if !sortedIDs.isEmpty {
            sql += " AND doc_id IN (\(placeholders(sortedIDs.count)))"
        }

        sql += " ORDER BY doc_id DESC LIMIT ?"

        let statement = try prepare(sql)
        defer {
            sqlite3_finalize(statement)
        }

        var parameter: Int32 = 1

        for id in sortedIDs {
            sqlite3_bind_int64(statement, parameter, id)
            parameter += 1
        }

        sqlite3_bind_int64(
            statement,
            parameter,
            Int64(max(1, resultLimit))
        )

        return try collectExcerpts(
            from: statement,
            resultLimit: resultLimit,
            maxCharacters: maxCharacters,
            readScore: false
        )
    }

    private func collectExcerpts(
        from statement: OpaquePointer,
        resultLimit: Int,
        maxCharacters: Int,
        readScore: Bool
    ) throws -> [StudyExcerpt] {
        var results: [StudyExcerpt] = []
        var usedCharacters = 0

        while results.count < resultLimit {
            let code = sqlite3_step(statement)

            if code == SQLITE_DONE {
                break
            }

            guard code == SQLITE_ROW else {
                throw LibraryError.database(lastErrorMessage())
            }

            let text = columnText(statement, 3)

            guard usedCharacters + text.count <= maxCharacters else {
                continue
            }

            usedCharacters += text.count
            results.append(
                StudyExcerpt(
                    title: columnText(statement, 1),
                    location: columnText(statement, 2),
                    text: text,
                    score: readScore
                        ? sqlite3_column_double(statement, 4)
                        : 0
                )
            )
        }

        return results
    }

    private func placeholders(
        _ count: Int
    ) -> String {
        Array(
            repeating: "?",
            count: count
        )
        .joined(separator: ",")
    }
}
