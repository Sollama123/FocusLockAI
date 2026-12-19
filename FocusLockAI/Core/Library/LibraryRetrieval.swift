import Foundation

enum StudyRetrieval {
    static let maximumExcerptCount = 6
    static let maximumReferenceCharacters = 12_000
    static let maximumQueryTerms = 16

    private static let stopWords: Set<String> = [
        "a", "about", "after", "again", "all", "also", "am", "an", "and",
        "answer", "any", "are", "as", "at", "be", "because", "been",
        "before", "being", "between", "both", "based", "but", "by", "can",
        "could", "did", "do", "does", "doing", "down", "during", "each",
        "explain", "explanation", "few", "for", "from", "further", "give",
        "had", "has", "have", "having", "he", "help", "her", "here", "hers",
        "herself", "him", "himself", "his", "how", "i", "if", "in", "into",
        "is", "it", "its", "itself", "just", "learn", "learning", "material",
        "materials", "me", "memory", "more", "most", "my", "myself", "need",
        "no", "nor", "not", "note", "notes", "now", "of", "off", "on", "once",
        "only", "or", "other", "our", "ours", "ourselves", "out", "over",
        "own", "please", "question", "reference", "references", "said",
        "same", "say", "says", "she", "should", "show", "so", "some",
        "student", "study", "such", "tell", "than", "that", "the", "their", "theirs", "them",
        "themselves", "then", "there", "these", "they", "this", "those",
        "through", "to", "too", "under", "until", "up", "use", "using",
        "very", "was", "we", "were", "what", "when", "where", "which",
        "while", "who", "whom", "why", "will", "with", "would", "write",
        "written", "you", "your", "yours", "yourself", "yourselves"
    ]

    static func searchTerms(
        in text: String,
        limit: Int = maximumQueryTerms
    ) -> [String] {
        guard limit > 0 else {
            return []
        }

        var seen = Set<String>()
        var terms: [String] = []

        let tokens = text.lowercased().split {
            !$0.isLetter && !$0.isNumber
        }

        for token in tokens {
            guard token.count <= 64 else {
                continue
            }

            let value = String(token)

            if value.count == 1 {
                guard value.allSatisfy(\.isNumber) else {
                    continue
                }
            }

            guard !stopWords.contains(value) else {
                continue
            }

            guard seen.insert(value).inserted else {
                continue
            }

            terms.append(value)

            if terms.count >= limit {
                break
            }
        }

        return terms
    }

    static func ftsQuery(
        from terms: [String]
    ) -> String? {
        guard !terms.isEmpty else {
            return nil
        }

        return terms.map { term in
            let escaped = term.replacingOccurrences(
                of: "\"",
                with: "\"\""
            )
            return "\"\(escaped)\""
        }
        .joined(separator: " OR ")
    }

    static func ftsQuery(
        for text: String
    ) -> String? {
        ftsQuery(from: searchTerms(in: text))
    }

    static func format(
        excerpts: [StudyExcerpt],
        maxCharacters: Int = maximumReferenceCharacters
    ) -> String {
        guard maxCharacters > 0 else {
            return ""
        }

        var output = ""

        for excerpt in excerpts {
            let title = excerpt.title.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            let safeTitle = title.isEmpty ? "Study Material" : title
            let location = excerpt.location.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            let safeLocation = location.isEmpty ? "Document" : location

            let block = """
            # \(safeTitle)

            [Source: \(safeTitle), \(safeLocation)]

            \(excerpt.text)
            """

            if output.isEmpty {
                guard block.count <= maxCharacters else {
                    return String(block.prefix(maxCharacters))
                }

                output = block
                continue
            }

            let candidate = output + "\n\n---\n\n" + block

            guard candidate.count <= maxCharacters else {
                break
            }

            output = candidate
        }

        return output
    }
}

struct PersonalNoteChunk: Equatable, Sendable {
    let location: String
    let text: String
}

enum PersonalNoteRetrieval {
    static func chunks(
        from notes: String
    ) -> [PersonalNoteChunk] {
        let trimmed = notes.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !trimmed.isEmpty else {
            return []
        }

        let pieces = DocumentChunker.split(
            trimmed,
            maxCharacters: DocumentChunker.maximumChunkCharacters,
            overlap: DocumentChunker.overlapCharacters
        )

        return pieces.enumerated().map { index, piece in
            PersonalNoteChunk(
                location: pieces.count > 1
                    ? "Part \(index + 1)"
                    : "Document",
                text: piece
            )
        }
    }

    static func excerpts(
        from chunks: [PersonalNoteChunk],
        query: String,
        limit: Int = 3,
        maxCharacters: Int = 3_500,
        fallbackToOverview: Bool = true
    ) -> [StudyExcerpt] {
        guard !chunks.isEmpty, limit > 0, maxCharacters > 0 else {
            return []
        }

        let terms = StudyRetrieval.searchTerms(in: query)
        var ordered: [PersonalNoteChunk]
        var scores: [Double]

        if terms.isEmpty {
            ordered = chunks
            scores = Array(repeating: 0, count: chunks.count)
        } else {
            let scored = chunks.enumerated().map {
                index,
                chunk -> (index: Int, chunk: PersonalNoteChunk, score: Double) in
                let text = chunk.text.lowercased()
                let title = "personal notes".lowercased()
                var score = 0.0

                for term in terms {
                    let textMatches = occurrences(of: term, in: text)
                    let titleMatches = occurrences(of: term, in: title)

                    score += Double(textMatches)
                    score += Double(titleMatches) * 3.0
                }

                return (index, chunk, score)
            }
            .filter { $0.score > 0 }
            .sorted {
                if $0.score != $1.score {
                    return $0.score > $1.score
                }

                return $0.index < $1.index
            }

            if scored.isEmpty {
                if fallbackToOverview {
                    ordered = chunks
                    scores = Array(repeating: 0, count: chunks.count)
                } else {
                    ordered = []
                    scores = []
                }
            } else {
                ordered = scored.map(\.chunk)
                scores = scored.map(\.score)
            }
        }

        guard !ordered.isEmpty else {
            return []
        }

        var results: [StudyExcerpt] = []
        var used = 0

        for (index, chunk) in ordered.enumerated() {
            guard results.count < limit else {
                break
            }

            guard chunk.text.count <= maxCharacters - used else {
                continue
            }

            used += chunk.text.count
            results.append(
                StudyExcerpt(
                    title: "Personal Notes",
                    location: chunk.location,
                    text: chunk.text,
                    score: scores[index]
                )
            )
        }

        return results
    }

    private static func occurrences(
        of term: String,
        in text: String
    ) -> Int {
        guard !term.isEmpty, !text.isEmpty else {
            return 0
        }

        var count = 0
        var searchRange = text.startIndex..<text.endIndex

        while let range = text.range(
            of: term,
            options: [],
            range: searchRange
        ) {
            count += 1
            searchRange = range.upperBound..<text.endIndex

            if count >= 50 {
                break
            }
        }

        return count
    }
}
