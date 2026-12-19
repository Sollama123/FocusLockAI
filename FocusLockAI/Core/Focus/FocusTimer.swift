import Foundation

struct FocusSessionGeneration: Equatable {
    private(set) var current: UInt64 = 0

    mutating func begin() -> UInt64 {
        current &+= 1
        return current
    }

    mutating func invalidate() {
        current &+= 1
    }

    func accepts(_ token: UInt64, isActive: Bool) -> Bool {
        isActive && token == current
    }
}

struct FocusTimer: Equatable {
    struct TickResult: Equatable {
        var didComplete = false
        var didExpireSafety = false
        var didDetectSleep = false
    }

    static let idleThreshold: TimeInterval = 180
    static let sleepGapTolerance: TimeInterval = 2

    let totalSeconds: Int
    let safetyDeadline: Date
    private(set) var remainingSeconds: Int
    private(set) var focusedSeconds: Double
    private(set) var isIdle: Bool
    private(set) var isFinished = false

    private var lastUptime: TimeInterval
    private var lastWall: Date

    init(duration: Int, uptime: TimeInterval, wall: Date) {
        let bounded = max(0, duration)
        totalSeconds = bounded
        remainingSeconds = bounded
        focusedSeconds = 0
        isIdle = false
        safetyDeadline = wall.addingTimeInterval(
            max(Double(bounded) * 2, Double(bounded) + 3_600)
        )
        lastUptime = uptime
        lastWall = wall
    }

    var progress: Double {
        guard totalSeconds > 0 else {
            return 0
        }

        return min(1, max(0, focusedSeconds / Double(totalSeconds)))
    }

    mutating func tick(
        uptime: TimeInterval,
        wall: Date,
        idleSeconds: TimeInterval
    ) -> TickResult {
        var result = TickResult()

        guard !isFinished else {
            return result
        }

        let monotonicDelta = uptime - lastUptime
        let wallDelta = wall.timeIntervalSince(lastWall)
        lastUptime = uptime
        lastWall = wall

        guard monotonicDelta >= 0, wallDelta >= 0 else {
            return result
        }

        // A wall-clock jump ahead of the monotonic clock means the machine slept.
        let slept = wallDelta - monotonicDelta > Self.sleepGapTolerance
        let nowIdle = slept || idleSeconds >= Self.idleThreshold

        result.didDetectSleep = slept

        if nowIdle != isIdle {
            isIdle = nowIdle
        }

        if !nowIdle, !slept, totalSeconds > 0 {
            // Legitimate delayed callbacks count in full; only sleep is excluded.
            focusedSeconds = min(
                Double(totalSeconds),
                focusedSeconds + monotonicDelta
            )
        }

        remainingSeconds = max(
            0,
            totalSeconds - Int(focusedSeconds.rounded(.down))
        )

        if totalSeconds == 0 || remainingSeconds == 0 {
            remainingSeconds = 0
            isFinished = true
            result.didComplete = true
            return result
        }

        if wall >= safetyDeadline {
            isFinished = true
            result.didExpireSafety = true
        }

        return result
    }
}
