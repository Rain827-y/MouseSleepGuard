import AppKit

/// The popover contains only the two persistent settings.
final class SettingsView: NSViewController {
    static let panelSize = NSSize(width: 216, height: 98)
    let protection = NSSwitch()
    let login = NSSwitch()
    var onProtection: (Bool) -> Void = { _ in }
    var onLogin: (Bool) -> Void = { _ in }

    override func loadView() {
        let size = Self.panelSize
        let root = NSView(frame: NSRect(origin: .zero, size: size))
        view = root
        // NSPopover can recompute its width from fittingSize after presentation.
        // A preferred size alone is not a layout constraint.
        NSLayoutConstraint.activate([
            root.widthAnchor.constraint(equalToConstant: size.width),
            root.heightAnchor.constraint(equalToConstant: size.height)
        ])
        preferredContentSize = size

        for (label, toggle, action, offset) in [
            ("禁止鼠标唤醒", protection, #selector(protectionChanged), -21.5),
            ("登录时启动", login, #selector(loginChanged), 21.5)
        ] {
            let text = NSTextField(labelWithString: label)
            text.font = .systemFont(ofSize: 14, weight: .medium)
            text.textColor = .labelColor
            text.setAccessibilityElement(false)
            text.setContentCompressionResistancePriority(.required, for: .horizontal)
            toggle.setContentCompressionResistancePriority(.required, for: .horizontal)
            toggle.target = self
            toggle.action = action
            toggle.setAccessibilityLabel(label)
            toggle.controlSize = .regular
            text.translatesAutoresizingMaskIntoConstraints = false
            toggle.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(text)
            root.addSubview(toggle)
            NSLayoutConstraint.activate([
                text.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
                text.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -16),
                text.centerYAnchor.constraint(equalTo: toggle.centerYAnchor),
                toggle.centerYAnchor.constraint(equalTo: root.centerYAnchor, constant: offset),
                toggle.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18)
            ])
        }
        let line = NSBox()
        line.boxType = .separator
        line.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            line.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            line.centerYAnchor.constraint(equalTo: root.centerYAnchor),
            line.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    func refresh(protect: Bool, atLogin: Bool) {
        protection.state = protect ? .on : .off
        login.state = atLogin ? .on : .off
    }

    @objc private func protectionChanged() { onProtection(protection.state == .on) }
    @objc private func loginChanged() { onLogin(login.state == .on) }

    override func cancelOperation(_ sender: Any?) {
        view.window?.performClose(sender)
    }
}
