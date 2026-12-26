import Foundation

/// The clock is system uptime, so minutes spent in deep sleep do not consume
/// the lock-screen safety timeout. All inputs arrive on the main run loop.
public final class GuardCycle {
    public enum Phase: Equatable {
        case idle, testing, sleeping, waitingForUnlock
    }
    public enum Session {
        case unlocked, locked, unknown
    }
    public enum Reason: String {
        case testDone = "测试结束"
        case unlocked = "屏幕已解锁"
        case active = "已返回桌面"
        case timeout = "亮屏安全超时"
        case cancelled = "睡眠取消"
        case manual = "手动恢复"
        case exit = "应用退出"
        case switched = "用户切换"
    }

    public private(set) var phase: Phase = .idle
    public private(set) var paused = false
    private var entered: TimeInterval = 0
    private var visibleSince: TimeInterval?
    private let acquire: () throws -> Void
    private let release: (Reason) -> Void

    public init(acquire: @escaping () throws -> Void, release: @escaping (Reason) -> Void) {
        self.acquire = acquire
        self.release = release
    }

    public func setPaused(_ paused: Bool) {
        self.paused = paused
        if paused { stop(.manual) }
    }

    public func test(now: TimeInterval) throws {
        guard phase == .idle, !paused else { return }
        try acquire()
        enter(.testing, now)
    }

    public func willSleep(now: TimeInterval) throws {
        guard !paused, phase != .sleeping else { return }
        if phase == .idle { try acquire() }
        enter(.sleeping, now)
    }

    public func woke(now: TimeInterval) {
        guard phase == .sleeping else { return }
        enter(.waitingForUnlock, now)
    }

    public func unlocked() {
        if phase == .sleeping || phase == .waitingForUnlock { stop(.unlocked) }
    }

    public func tick(now: TimeInterval, displayOn: Bool, session: Session) {
        switch phase {
        case .idle: return
        case .testing:
            if now - entered >= 8 { stop(.testDone) }
            return
        case .sleeping, .waitingForUnlock:
            // A dark wake for maintenance must not re-enable the mouse.
            guard displayOn else {
                visibleSince = nil
                return
            }
            let start = visibleSince ?? now
            visibleSince = start
            // Also handle a missing wake notification or aborted sleep.
            let grace: TimeInterval = phase == .sleeping ? 12 : 2
            if session == .unlocked && now - start >= grace {
                stop(.active)
            } else if now - start >= 120 {
                stop(.timeout)
            }
        }
    }

    public func stop(_ reason: Reason) {
        guard phase != .idle else { return }
        phase = .idle
        visibleSince = nil
        release(reason)
    }

    private func enter(_ next: Phase, _ now: TimeInterval) {
        phase = next
        entered = now
        visibleSince = nil
    }
}
