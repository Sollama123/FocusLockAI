import Foundation

struct LibraryDocument: Identifiable, Equatable, Sendable {
    let id: Int64
    let title: String
    let sourcePath: String?
    let format: String
    let characterCount: Int
    let chunkCount: Int
    let importedAt: Date
}

struct StudyExcerpt: Equatable, Sendable {
    let title: String
    let location: String
    let text: String
    let score: Double
}

enum LibraryInsertOutcome: Equatable, Sendable {
    case inserted(LibraryDocument)
    case duplicate
}

enum LibraryError: LocalizedError, Equatable {
    case unavailable
    case emptyDocument
    case database(String)

    var errorDescription: String? {
        switch self {
        case .unavailable:
            return "The study library is unavailable."

        case .emptyDocument:
            return "The document has no readable text to index."

        case .database(let message):
            return "The study library could not be used: \(message)"
        }
    }
}

struct LibraryChunkDraft: Equatable, Sendable {
    let location: String
    let text: String
}

enum DocumentChunker {
    static let maximumChunkCharacters = 1_400
    static let overlapCharacters = 160

    static func chunks(
        for document: ImportedDocument
    ) -> [LibraryChunkDraft] {
        var result: [LibraryChunkDraft] = []

        for section in document.sections {
            let location = normalizedLocation(section.location)
            let pieces = split(
                section.text,
                maxCharacters: maximumChunkCharacters,
                overlap: overlapCharacters
            )

            guard !pieces.isEmpty else {
                continue
            }

            for (index, piece) in pieces.enumerated() {
                let label = pieces.count > 1
                    ? "\(location), part \(index + 1)"
                    : location

                result.append(
                    LibraryChunkDraft(
                        location: label,
                        text: piece
                    )
                )
            }
        }

        return result
    }

    static func split(
        _ raw: String,
        maxCharacters: Int,
        overlap: Int
    ) -> [String] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !normalized.isEmpty, maxCharacters > 0 else {
            return []
        }

        guard normalized.count > maxCharacters else {
            return [normalized]
        }

        let safeOverlap = min(max(0, overlap), maxCharacters / 3)
        let paragraphs = normalized
            .components(separatedBy: "\n\n")
            .map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }

        var chunks: [String] = []
        var current = ""

        func appendCurrent() {
            let value = current.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            if !value.isEmpty {
                chunks.append(value)
            }

            current = ""
        }

        for paragraph in paragraphs {
            if paragraph.count > maxCharacters {
                appendCurrent()

                let pieces = sliceLongParagraph(
                    paragraph,
                    maxCharacters: maxCharacters,
                    overlap: safeOverlap
                )

                chunks.append(contentsOf: pieces)
                current = safeOverlap > 0
                    ? trailingOverlap(
                        of: pieces.last ?? "",
                        maxCharacters: safeOverlap
                    )
                    : ""
                continue
            }

            let prefix = current.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            let candidate = prefix.isEmpty
                ? paragraph
                : prefix + "\n\n" + paragraph

            if candidate.count <= maxCharacters {
                current = candidate
                continue
            }

            if !prefix.isEmpty {
                chunks.append(prefix)
            }

            let tail = safeOverlap > 0
                ? trailingOverlap(
                    of: prefix,
                    maxCharacters: safeOverlap
                )
                : ""
            let withTail = tail.isEmpty
                ? paragraph
                : tail + "\n\n" + paragraph

            current = withTail.count <= maxCharacters
                ? withTail
                : paragraph
        }

        appendCurrent()

        return chunks
    }

    private static func normalizedLocation(
        _ raw: String
    ) -> String {
        let trimmed = raw.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        return trimmed.isEmpty ? "Document" : trimmed
    }

    private static func sliceLongParagraph(
        _ text: String,
        maxCharacters: Int,
        overlap: Int
    ) -> [String] {
        var pieces: [String] = []
        var start = text.startIndex

        while start < text.endIndex {
            let hardEnd = text.index(
                start,
                offsetBy: maxCharacters,
                limitedBy: text.endIndex
            ) ?? text.endIndex

            if hardEnd == text.endIndex {
                let piece = String(text[start..<hardEnd])
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                if !piece.isEmpty {
                    pieces.append(piece)
                }

                break
            }

            let searchStart = text.index(
                start,
                offsetBy: maxCharacters / 2,
                limitedBy: hardEnd
            ) ?? hardEnd

            var cut = hardEnd
            var cursor = hardEnd

            while cursor > searchStart {
                let previous = text.index(before: cursor)

                if text[previous].isWhitespace {
                    cut = previous
                    break
                }

                cursor = previous
            }

            let piece = String(text[start..<cut])
                .trimmingCharacters(in: .whitespacesAndNewlines)

            if !piece.isEmpty {
                pieces.append(piece)
            }

            var next = cut

            if overlap > 0, cut > start {
                let back = text.index(
                    cut,
                    offsetBy: -min(
                        overlap,
                        text.distance(from: start, to: cut)
                    ),
                    limitedBy: start
                ) ?? start

                if back < cut {
                    var candidate = back

                    while candidate < cut,
                          text[candidate].isWhitespace {
                        candidate = text.index(after: candidate)
                    }

                    next = candidate < cut ? candidate : cut
                }
            }

            if next <= start {
                next = cut
            }

            start = next
        }

        return pieces
    }

    private static func trailingOverlap(
        of text: String,
        maxCharacters: Int
    ) -> String {
        guard maxCharacters > 0 else {
            return ""
        }

        guard text.count > maxCharacters else {
            return text.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
        }

        let start = text.index(
            text.endIndex,
            offsetBy: -maxCharacters
        )
        let suffix = text[start...]

        if let whitespace = suffix.firstIndex(where: \.isWhitespace) {
            let after = suffix.index(after: whitespace)

            if after < suffix.endIndex {
                return String(suffix[after...])
                    .trimmingCharacters(
                        in: .whitespacesAndNewlines
                    )
            }
        }

        return String(suffix).trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }
}
