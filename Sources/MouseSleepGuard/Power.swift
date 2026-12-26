import AppKit
import PowerBridge
import GuardCore

final class PowerMonitor {
    private var port: IONotificationPortRef?
    private var notifier: io_object_t = 0
    private var root: io_connect_t = 0
    var onSleep: () -> Void = {}
    var onWake: () -> Void = {}
    var onCancel: () -> Void = {}

    func start() -> Bool {
        root = IORegisterForSystemPower(Unmanaged.passUnretained(self).toOpaque(), &port,
            { context, _, message, argument in
                guard let context else { return }
                let observer = Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue()
                observer.handle(message, argument)
            }, &notifier)
        guard root != 0, let port,
              let source = IONotificationPortGetRunLoopSource(port)?.takeUnretainedValue() else { return false }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        return true
    }

    private func handle(_ message: natural_t, _ argument: UnsafeMutableRawPointer?) {
        switch message {
        case guardCanSleep, guardWillSleep:
            // Never veto or wait for a dialog. Acknowledge even on HID failure.
            defer { IOAllowPowerChange(root, Int(bitPattern: argument)) }
            if message == guardWillSleep { onSleep() }
        case guardPoweredOn: onWake()
        case guardCancelled: onCancel()
        default: break
        }
    }

    deinit {
        if notifier != 0 { IODeregisterForSystemPower(&notifier) }
        if root != 0 { IOServiceClose(root) }
        if let port { IONotificationPortDestroy(port) }
    }
}

func currentSession() -> GuardCycle.Session {
    guard let state = CGSessionCopyCurrentDictionary() as? [String: Any],
          state["kCGSSessionOnConsoleKey"] as? Bool == true,
          state["kCGSessionLoginDoneKey"] as? Bool == true else { return .unknown }
    return state["CGSSessionScreenIsLocked"] as? Bool == true ? .locked : .unlocked
}

func displayIsOn() -> Bool {
    let display = CGMainDisplayID()
    return display != kCGNullDirectDisplay && CGDisplayIsActive(display) != 0 && CGDisplayIsAsleep(display) == 0
}
