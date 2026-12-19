import Foundation

struct TutorMessage: Identifiable, Equatable, Sendable {
    enum Role: String, Equatable, Sendable {
        case user
        case assistant
    }

    let id: UUID
    let role: Role
    let text: String

    init(
        id: UUID = UUID(),
        role: Role,
        text: String
    ) {
        self.id = id
        self.role = role
        self.text = text
    }
}

enum TutorConversation {
    static let maximumHistoryPairs = 6
    static let maximumHistoryCharacters = 18_000
    static let maximumSingleMessageCharacters = 6_000

    static func outboundHistory(
        from messages: [TutorMessage]
    ) -> [TutorMessage] {
        guard messages.count >= 2 else {
            return []
        }

        var pairs: [[TutorMessage]] = []
        var index = 0

        while index + 1 < messages.count {
            let first = messages[index]
            let second = messages[index + 1]

            if first.role == .user, second.role == .assistant {
                pairs.append([first, second])
                index += 2
            } else {
                index += 1
            }
        }

        guard !pairs.isEmpty else {
            return []
        }

        var selected: [[TutorMessage]] = []
        var characterCount = 0

        for pair in pairs.reversed() {
            guard selected.count < maximumHistoryPairs else {
                break
            }

            let pairCharacters = pair.reduce(0) {
                $0 + min(
                    $1.text.count,
                    maximumSingleMessageCharacters
                )
            }

            if !selected.isEmpty,
               characterCount + pairCharacters
                > maximumHistoryCharacters {
                break
            }

            selected.append(pair)
            characterCount += pairCharacters
        }

        return selected.reversed().flatMap { pair in
            pair.map(trimmed)
        }
    }

    private static func trimmed(
        _ message: TutorMessage
    ) -> TutorMessage {
        guard
            message.text.count > maximumSingleMessageCharacters
        else {
            return message
        }

        return TutorMessage(
            id: message.id,
            role: message.role,
            text: String(
                message.text.prefix(
                    maximumSingleMessageCharacters
                )
            ) + "…"
        )
    }
}
