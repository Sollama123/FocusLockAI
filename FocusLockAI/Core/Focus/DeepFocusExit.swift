import Foundation

enum DeepFocusExitPolicy {
    static let cooldownSeconds = 150
    static let minimumReflectionWords = 25
    static let maximumReflectionCharacters = 4_000

    static let reflectionPrompt = """
    Why do you want to stop right now, and what will you do when you return to your work?
    """

    static let passage = """
    Attention is the beginning of devotion. When you choose one task and return to it patiently, you are not merely finishing work; you are practicing the quiet strength of keeping a promise to yourself. Stay here a little longer. Let the next small step be enough, and trust that steady effort will carry you further than a sudden burst of speed.
    """

    static func cooldownRemaining(
        startedAtUptime: TimeInterval,
        nowUptime: TimeInterval
    ) -> Int {
        let elapsed = max(0, nowUptime - startedAtUptime)

        return max(
            0,
            Int(ceil(Double(cooldownSeconds) - elapsed))
        )
    }

    static func formattedCountdown(
        seconds: Int
    ) -> String {
        let bounded = max(0, seconds)

        return String(
            format: "%d:%02d",
            bounded / 60,
            bounded % 60
        )
    }

    static func reflectionWordCount(
        _ text: String
    ) -> Int {
        text.split {
            $0.isWhitespace || $0.isNewline
        }
        .filter { token in
            token.contains {
                $0.isLetter || $0.isNumber
            }
        }
        .count
    }

    static func canExit(
        reflection: String,
        typedPassage: String,
        startedAtUptime: TimeInterval,
        nowUptime: TimeInterval
    ) -> Bool {
        cooldownRemaining(
            startedAtUptime: startedAtUptime,
            nowUptime: nowUptime
        ) == 0
            && reflectionWordCount(reflection)
                >= minimumReflectionWords
            && typedPassage == passage
    }
}
