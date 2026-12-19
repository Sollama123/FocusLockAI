import XCTest
@testable import FocusLockAI

final class FocusTimerTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testFocusTimerCountsElapsedTimeAndCompletesOnce() {
        var timer = FocusTimer(
            duration: 10,
            uptime: 0,
            wall: start
        )

        XCTAssertEqual(timer.totalSeconds, 10)
        XCTAssertEqual(timer.remainingSeconds, 10)
        XCTAssertEqual(timer.focusedSeconds, 0)
        XCTAssertEqual(timer.progress, 0)
        XCTAssertFalse(timer.isIdle)
        XCTAssertFalse(timer.isFinished)

        let partial = timer.tick(
            uptime: 4,
            wall: start.addingTimeInterval(4),
            idleSeconds: 0
        )

        XCTAssertEqual(partial, FocusTimer.TickResult())
        XCTAssertEqual(timer.focusedSeconds, 4, accuracy: 0.0001)
        XCTAssertEqual(timer.remainingSeconds, 6)
        XCTAssertEqual(timer.progress, 0.4, accuracy: 0.0001)

        let completed = timer.tick(
            uptime: 25,
            wall: start.addingTimeInterval(25),
            idleSeconds: 0
        )

        XCTAssertTrue(completed.didComplete)
        XCTAssertFalse(completed.didExpireSafety)
        XCTAssertFalse(completed.didDetectSleep)
        XCTAssertTrue(timer.isFinished)
        XCTAssertEqual(timer.focusedSeconds, 10, accuracy: 0.0001)
        XCTAssertEqual(timer.remainingSeconds, 0)
        XCTAssertEqual(timer.progress, 1)

        let afterCompletion = timer.tick(
            uptime: 40,
            wall: start.addingTimeInterval(40),
            idleSeconds: 0
        )

        XCTAssertEqual(afterCompletion, FocusTimer.TickResult())
        XCTAssertEqual(timer.focusedSeconds, 10, accuracy: 0.0001)
    }

    func testDelayedCallbacksCountInFull() {
        var timer = FocusTimer(
            duration: 100,
            uptime: 50,
            wall: start
        )

        let result = timer.tick(
            uptime: 80,
            wall: start.addingTimeInterval(30),
            idleSeconds: 0
        )

        XCTAssertFalse(result.didComplete)
        XCTAssertEqual(timer.focusedSeconds, 30, accuracy: 0.0001)
        XCTAssertEqual(timer.remainingSeconds, 70)
    }

    func testFractionalWallAndMonotonicDeltasStayBounded() {
        var timer = FocusTimer(
            duration: 60,
            uptime: 100,
            wall: start
        )

        _ = timer.tick(
            uptime: 110,
            wall: start.addingTimeInterval(10),
            idleSeconds: 0
        )

        XCTAssertEqual(timer.focusedSeconds, 10, accuracy: 0.0001)

        // A fractional wall delta slightly shorter than the monotonic delta is
        // ordinary scheduling jitter, not sleep.
        let result = timer.tick(
            uptime: 120.5,
            wall: start.addingTimeInterval(20.4),
            idleSeconds: 0
        )

        XCTAssertFalse(result.didDetectSleep)
        XCTAssertEqual(timer.focusedSeconds, 20.5, accuracy: 0.0001)
        XCTAssertEqual(timer.remainingSeconds, 40)
        XCTAssertLessThanOrEqual(timer.progress, 1)
        XCTAssertGreaterThanOrEqual(timer.progress, 0)
    }

    func testSleepGapPausesFocusAndResumesAfterward() {
        var timer = FocusTimer(
            duration: 100,
            uptime: 0,
            wall: start
        )

        _ = timer.tick(
            uptime: 10,
            wall: start.addingTimeInterval(10),
            idleSeconds: 0
        )

        XCTAssertEqual(timer.focusedSeconds, 10, accuracy: 0.0001)

        // Wall clock advances 50 seconds while monotonic uptime advances 5:
        // the machine slept for 45 seconds and that time does not count.
        let slept = timer.tick(
            uptime: 15,
            wall: start.addingTimeInterval(60),
            idleSeconds: 0
        )

        XCTAssertTrue(slept.didDetectSleep)
        XCTAssertTrue(timer.isIdle)
        XCTAssertEqual(timer.focusedSeconds, 10, accuracy: 0.0001)
        XCTAssertEqual(timer.remainingSeconds, 90)

        let resumed = timer.tick(
            uptime: 16,
            wall: start.addingTimeInterval(61),
            idleSeconds: 0
        )

        XCTAssertFalse(resumed.didDetectSleep)
        XCTAssertFalse(timer.isIdle)
        XCTAssertEqual(timer.focusedSeconds, 11, accuracy: 0.0001)
        XCTAssertEqual(timer.remainingSeconds, 89)
    }

    func testSleepGapToleranceBoundary() {
        var timer = FocusTimer(
            duration: 100,
            uptime: 0,
            wall: start
        )

        // Exactly 2 seconds of wall-vs-monotonic drift is tolerated.
        let withinTolerance = timer.tick(
            uptime: 10,
            wall: start.addingTimeInterval(12),
            idleSeconds: 0
        )

        XCTAssertFalse(withinTolerance.didDetectSleep)
        XCTAssertEqual(timer.focusedSeconds, 10, accuracy: 0.0001)

        let beyondTolerance = timer.tick(
            uptime: 20,
            wall: start.addingTimeInterval(24.5),
            idleSeconds: 0
        )

        XCTAssertTrue(beyondTolerance.didDetectSleep)
        XCTAssertTrue(timer.isIdle)
        XCTAssertEqual(timer.focusedSeconds, 10, accuracy: 0.0001)
    }

    func testIdleThresholdPausesAndResumesFocus() {
        var timer = FocusTimer(
            duration: 100,
            uptime: 0,
            wall: start
        )

        _ = timer.tick(
            uptime: 5,
            wall: start.addingTimeInterval(5),
            idleSeconds: 179.9
        )

        XCTAssertFalse(timer.isIdle)
        XCTAssertEqual(timer.focusedSeconds, 5, accuracy: 0.0001)

        let becameIdle = timer.tick(
            uptime: 10,
            wall: start.addingTimeInterval(10),
            idleSeconds: 180
        )

        XCTAssertFalse(becameIdle.didDetectSleep)
        XCTAssertTrue(timer.isIdle)
        XCTAssertEqual(timer.focusedSeconds, 5, accuracy: 0.0001)
        XCTAssertEqual(timer.remainingSeconds, 95)

        _ = timer.tick(
            uptime: 15,
            wall: start.addingTimeInterval(15),
            idleSeconds: 200
        )

        XCTAssertTrue(timer.isIdle)
        XCTAssertEqual(timer.focusedSeconds, 5, accuracy: 0.0001)

        _ = timer.tick(
            uptime: 20,
            wall: start.addingTimeInterval(20),
            idleSeconds: 10
        )

        XCTAssertFalse(timer.isIdle)
        XCTAssertEqual(timer.focusedSeconds, 10, accuracy: 0.0001)
        XCTAssertEqual(timer.remainingSeconds, 90)
    }

    func testNegativeDeltasAreIgnored() {
        var timer = FocusTimer(
            duration: 100,
            uptime: 5,
            wall: start
        )

        _ = timer.tick(
            uptime: 10,
            wall: start.addingTimeInterval(5),
            idleSeconds: 0
        )

        XCTAssertEqual(timer.focusedSeconds, 5, accuracy: 0.0001)

        // Monotonic uptime moved backwards.
        _ = timer.tick(
            uptime: 9,
            wall: start.addingTimeInterval(6),
            idleSeconds: 0
        )

        XCTAssertEqual(timer.focusedSeconds, 5, accuracy: 0.0001)
        XCTAssertEqual(timer.remainingSeconds, 95)

        // Wall clock moved backwards.
        _ = timer.tick(
            uptime: 11,
            wall: start.addingTimeInterval(4),
            idleSeconds: 0
        )

        XCTAssertEqual(timer.focusedSeconds, 5, accuracy: 0.0001)
        XCTAssertEqual(timer.remainingSeconds, 95)

        // Normal increments resume from the latest samples.
        _ = timer.tick(
            uptime: 12,
            wall: start.addingTimeInterval(6),
            idleSeconds: 0
        )

        XCTAssertEqual(timer.focusedSeconds, 6, accuracy: 0.0001)
        XCTAssertEqual(timer.remainingSeconds, 94)
    }

    func testSafetyDeadlineExpiresWhileIdle() {
        var timer = FocusTimer(
            duration: 60,
            uptime: 0,
            wall: start
        )

        let nearDeadline = timer.tick(
            uptime: 10,
            wall: start.addingTimeInterval(3_659.9),
            idleSeconds: 999
        )

        XCTAssertFalse(nearDeadline.didExpireSafety)
        XCTAssertFalse(nearDeadline.didComplete)
        XCTAssertTrue(timer.isIdle)
        XCTAssertEqual(timer.focusedSeconds, 0, accuracy: 0.0001)

        let expired = timer.tick(
            uptime: 11,
            wall: start.addingTimeInterval(3_660),
            idleSeconds: 999
        )

        XCTAssertTrue(expired.didExpireSafety)
        XCTAssertFalse(expired.didComplete)
        XCTAssertTrue(timer.isFinished)
        XCTAssertEqual(timer.focusedSeconds, 0, accuracy: 0.0001)
        XCTAssertEqual(timer.remainingSeconds, 60)

        let afterward = timer.tick(
            uptime: 12,
            wall: start.addingTimeInterval(3_661),
            idleSeconds: 999
        )

        XCTAssertFalse(afterward.didExpireSafety)
        XCTAssertFalse(afterward.didComplete)
    }

    func testZeroOrNegativeDurationCompletesImmediately() {
        var negative = FocusTimer(
            duration: -5,
            uptime: 0,
            wall: start
        )

        XCTAssertEqual(negative.totalSeconds, 0)
        XCTAssertEqual(negative.remainingSeconds, 0)
        XCTAssertEqual(negative.progress, 0)

        let negativeResult = negative.tick(
            uptime: 0,
            wall: start,
            idleSeconds: 0
        )

        XCTAssertTrue(negativeResult.didComplete)
        XCTAssertFalse(negativeResult.didExpireSafety)
        XCTAssertTrue(negative.isFinished)
        XCTAssertEqual(negative.focusedSeconds, 0)

        var zero = FocusTimer(
            duration: 0,
            uptime: 0,
            wall: start
        )

        let zeroResult = zero.tick(
            uptime: 1,
            wall: start.addingTimeInterval(1),
            idleSeconds: 0
        )

        XCTAssertTrue(zeroResult.didComplete)
        XCTAssertTrue(zero.isFinished)
        XCTAssertEqual(zero.remainingSeconds, 0)
    }
}

final class FocusSessionGenerationTests: XCTestCase {
    func testGenerationOnlyAcceptsCurrentActiveToken() {
        var generation = FocusSessionGeneration()

        XCTAssertEqual(generation.current, 0)
        XCTAssertFalse(generation.accepts(0, isActive: false))

        let first = generation.begin()

        XCTAssertEqual(first, 1)
        XCTAssertEqual(generation.current, 1)
        XCTAssertTrue(generation.accepts(first, isActive: true))
        XCTAssertFalse(generation.accepts(first, isActive: false))
        XCTAssertFalse(generation.accepts(0, isActive: true))

        let second = generation.begin()

        XCTAssertEqual(second, 2)
        XCTAssertTrue(generation.accepts(second, isActive: true))
        XCTAssertFalse(generation.accepts(first, isActive: true))

        generation.invalidate()

        XCTAssertEqual(generation.current, 3)
        XCTAssertFalse(generation.accepts(second, isActive: true))
        XCTAssertFalse(generation.accepts(3, isActive: false))
    }
}
