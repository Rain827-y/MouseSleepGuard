import XCTest
@testable import GuardCore

final class CycleTests: XCTestCase {
    private var acquired = 0
    private var released = [GuardCycle.Reason]()
    private lazy var cycle = GuardCycle(acquire: { [unowned self] in self.acquired += 1 },
                                        release: { [unowned self] in self.released.append($0) })

    func testSleepDarkWakeUnlock() throws {
        try cycle.willSleep(now: 0)
        try cycle.willSleep(now: 0.1)
        cycle.woke(now: 3)
        cycle.tick(now: 7, displayOn: false, session: .unlocked)
        cycle.tick(now: 500, displayOn: false, session: .unlocked)
        try cycle.willSleep(now: 510)
        cycle.woke(now: 511)
        cycle.tick(now: 512, displayOn: true, session: .locked)
        cycle.woke(now: 515)
        cycle.tick(now: 520, displayOn: true, session: .locked)
        XCTAssertEqual(acquired, 1)
        XCTAssertTrue(released.isEmpty)
        cycle.unlocked()
        cycle.unlocked()
        XCTAssertEqual(released, [.unlocked])
        XCTAssertEqual(cycle.phase, .idle)
    }

    func testVisibleTimeoutDoesNotCountDarkWake() throws {
        try cycle.willSleep(now: 0)
        cycle.woke(now: 1)
        cycle.tick(now: 2, displayOn: true, session: .unknown)
        cycle.tick(now: 10, displayOn: false, session: .unknown)
        cycle.tick(now: 150, displayOn: true, session: .unknown)
        cycle.tick(now: 269, displayOn: true, session: .locked)
        XCTAssertTrue(released.isEmpty)
        cycle.tick(now: 270, displayOn: true, session: .locked)
        XCTAssertEqual(released, [.timeout])
    }

    func testCancelledAndPaused() throws {
        try cycle.willSleep(now: 0)
        cycle.stop(.cancelled)
        try cycle.willSleep(now: 2)
        cycle.setPaused(true)
        try cycle.willSleep(now: 3)
        try cycle.test(now: 3)
        XCTAssertEqual(acquired, 2)
        XCTAssertEqual(released, [.cancelled, .manual])
        cycle.setPaused(false)
        try cycle.willSleep(now: 4)
        cycle.stop(.exit)
        XCTAssertEqual(released, [.cancelled, .manual, .exit])
    }

    func testFailedAcquisitionCanRetry() throws {
        var fail = true
        struct Denied: Error {}
        let guardCycle = GuardCycle(acquire: { if fail { throw Denied() } },
                                    release: { [unowned self] in self.released.append($0) })
        XCTAssertThrowsError(try guardCycle.willSleep(now: 0))
        XCTAssertEqual(guardCycle.phase, .idle)
        guardCycle.woke(now: 2)
        guardCycle.unlocked()
        XCTAssertTrue(released.isEmpty)
        fail = false
        try guardCycle.willSleep(now: 5)
        guardCycle.unlocked()
        XCTAssertEqual(released, [.unlocked])
    }

    func testUnlockedFallbackAfterGrace() throws {
        try cycle.willSleep(now: 0)
        cycle.woke(now: 2)
        cycle.tick(now: 3, displayOn: true, session: .unlocked)
        cycle.tick(now: 4, displayOn: true, session: .unlocked)
        XCTAssertTrue(released.isEmpty)
        cycle.tick(now: 5, displayOn: true, session: .unlocked)
        XCTAssertEqual(released, [.active])
    }

    func testMissedWakeNotification() throws {
        try cycle.willSleep(now: 3)
        cycle.tick(now: 4, displayOn: true, session: .unlocked)
        cycle.tick(now: 16, displayOn: true, session: .unlocked)
        XCTAssertEqual(released, [.active])
    }

    func testEightSecondTest() throws {
        try cycle.test(now: 1)
        try cycle.test(now: 2)
        cycle.woke(now: 4)
        cycle.tick(now: 8.9, displayOn: true, session: .unlocked)
        XCTAssertTrue(released.isEmpty)
        cycle.tick(now: 9, displayOn: true, session: .unlocked)
        XCTAssertEqual(acquired, 1)
        XCTAssertEqual(released, [.testDone])
    }

    func testSleepDuringTest() throws {
        try cycle.test(now: 1)
        try cycle.willSleep(now: 4)
        cycle.tick(now: 12, displayOn: false, session: .unknown)
        XCTAssertEqual(acquired, 1)
        XCTAssertTrue(released.isEmpty)
        cycle.unlocked()
        XCTAssertEqual(released, [.unlocked])
    }
}
