import AppKit
import ServiceManagement
import PowerBridge
import GuardCore

final class Controller: NSObject, NSApplicationDelegate {
    let activity = Activity()
    private let mouse = Mouse()
    private let power = PowerMonitor()
    private let recovery = RecoveryKey()
    private let settings = SettingsView()
    private let popover = NSPopover()
    private let preference = "BlockMouseWake"
    private lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var timer: Timer?
    private var hasPower = false
    private var hasKey = false
    private var problem: String?
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private lazy var cycle = GuardCycle(acquire: { [unowned self] in
        let device = try self.mouse.take()
        self.activity.note("已断开 Bolt 全部 USB 接口，配置 1 → 0，设备 0x" + String(device, radix: 16))
        self.beginChecks()
    }, release: { [unowned self] reason in
        let status = self.mouse.release()
        self.timer?.invalidate()
        self.timer = nil
        self.activity.note(reason.rawValue + String(format: "，释放结果 0x%08x", status))
        if status != kIOReturnSuccess {
            self.problem = "恢复未确认，请重新插拔 Bolt 接收器"
        }
        self.updateToolTip()
    })

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: [preference: true])
        cycle.setPaused(!UserDefaults.standard.bool(forKey: preference))
        let icon = NSImage(systemSymbolName: "computermouse", accessibilityDescription: "MouseSleepGuard")
        icon?.isTemplate = true
        item.button?.image = icon
        item.button?.title = icon == nil ? "MSG" : ""
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        settings.onProtection = { [weak self] in self?.setProtection($0) }
        settings.onLogin = { [weak self] in self?.setLogin($0) }
        _ = settings.view
        popover.contentViewController = settings
        popover.contentSize = SettingsView.panelSize
        popover.behavior = .transient
        popover.animates = true
        power.onSleep = { [weak self] in self?.prepare() }
        power.onWake = { [weak self] in self?.wake() }
        power.onCancel = { [weak self] in self?.cycle.stop(.cancelled) }
        hasPower = power.start()
        recovery.action = { [weak self] in self?.setProtection(false) }
        hasKey = recovery.register()

        let workspace = NSWorkspace.shared.notificationCenter
        if !hasPower {
            workspace.addObserver(self, selector: #selector(prepare),
                                  name: NSWorkspace.willSleepNotification, object: nil)
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            workspace.addObserver(self, selector: #selector(wake), name: name, object: nil)
        }
        workspace.addObserver(self, selector: #selector(switched),
                              name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(unlocked),
            name: Notification.Name("com.apple.screenIsUnlocked"), object: nil,
            suspensionBehavior: .deliverImmediately)
        activity.note("启动，电源通知 \(hasPower ? "IOKit" : "NSWorkspace")，快捷键 \(hasKey)，USB 配置模式 v0.4.2")
        updateToolTip()
        if CommandLine.arguments.contains("--show") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.showPanel() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        cycle.stop(.exit)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        activity.note("退出")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { DispatchQueue.main.async { [weak self] in self?.showPanel() } }
        return false
    }

    @objc private func prepare() {
        guard !cycle.paused else { return }
        do {
            try cycle.willSleep(now: now)
            problem = nil
            activity.note("系统即将睡眠，保持接收器断开")
        } catch { failed(error) }
        updateToolTip()
    }

    @objc private func wake() {
        guard cycle.phase == .sleeping else { return }
        cycle.woke(now: now)
        activity.note("收到唤醒通知，等待解锁")
        updateToolTip()
    }

    @objc private func unlocked() { cycle.unlocked() }
    @objc private func switched() { cycle.stop(.switched) }

    private func beginChecks() {
        let checks = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.cycle.tick(now: self.now, displayOn: displayIsOn(), session: currentSession())
        }
        timer = checks
        RunLoop.main.add(checks, forMode: .common)
    }

    private func failed(_ error: Error) {
        if let failure = error as? DeviceFailure, failure.code == guardBusy {
            problem = "接收器正被其他应用独占"
        } else if let failure = error as? DeviceFailure, failure.code == guardDenied {
            problem = "系统拒绝 USB 访问"
        } else {
            problem = error.localizedDescription
        }
        activity.note("跳过本次接管，" + error.localizedDescription)
        updateToolTip()
    }

    private var status: String {
        if cycle.paused { return "已暂停" }
        if let problem { return problem }
        switch cycle.phase {
        case .testing: return "测试中，8 秒后自动恢复"
        case .sleeping: return "已接管鼠标"
        case .waitingForUnlock: return "等待解锁"
        case .idle: return "已启用，等待系统睡眠"
        }
    }

    private func updateToolTip() {
        item.button?.toolTip = "MouseSleepGuard · " + status
    }

    @objc private func togglePanel() {
        if popover.isShown { popover.performClose(nil) }
        else { showPanel() }
    }

    private func refreshSettings() {
        settings.refresh(protect: !cycle.paused, atLogin: SMAppService.mainApp.status == .enabled)
    }

    private func showPanel() {
        guard let button = item.button else { return }
        refreshSettings()
        NSApp.activate(ignoringOtherApps: true)
        popover.contentSize = SettingsView.panelSize
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        settings.view.window?.makeKey()
        if CommandLine.arguments.contains("--show") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, self.popover.isShown else { return }
                let size = self.settings.view.bounds.size
                self.activity.note("弹窗 \(size.width) × \(size.height)，禁止鼠标唤醒 \(self.settings.protection.state == .on)，登录时启动 \(self.settings.login.state == .on)")
            }
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if popover.isShown { refreshSettings() }
    }

    private func setProtection(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: preference)
        cycle.setPaused(!enabled)
        problem = nil
        activity.note(enabled ? "已开启禁止鼠标唤醒" : "已关闭禁止鼠标唤醒")
        refreshSettings()
        updateToolTip()
    }

    private func setLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        defer { refreshSettings() }
        do {
            if enabled {
                if service.status != .enabled && service.status != .requiresApproval {
                    try service.register()
                }
                if service.status == .requiresApproval {
                    popover.performClose(nil)
                    SMAppService.openSystemSettingsLoginItems()
                }
            } else if service.status == .enabled {
                try service.unregister()
            }
        } catch {
            activity.note("设置登录项失败，" + error.localizedDescription)
            popover.performClose(nil)
            NSAlert(error: error).runModal()
        }
    }
}
