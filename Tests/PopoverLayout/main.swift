import AppKit

// Run with scripts/check-layout.sh in a logged-in desktop session.
// Exercise the real AppKit popover without opening any USB device.
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let anchor = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
let panel = NSPopover()
let settings = SettingsView()
let button = anchor.button!
button.title = "·"
_ = settings.view
panel.contentViewController = settings
panel.contentSize = SettingsView.panelSize
panel.behavior = .transient
var iteration = 0

func testPanel() {
    settings.refresh(protect: true, atLogin: iteration == 0)
    panel.contentSize = SettingsView.panelSize
    panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    settings.view.window?.makeKey()
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
        let view = settings.view
        view.layoutSubtreeIfNeeded()
        let labels = view.subviews.compactMap { $0 as? NSTextField }
        let toggles = view.subviews.compactMap { $0 as? NSSwitch }
        print("Open \(iteration + 1), actual \(view.bounds), fitting \(view.fittingSize)")
        precondition(panel.isShown && view.bounds.size == SettingsView.panelSize)
        precondition(labels.count == 2 && toggles.count == 2)
        for (label, toggle) in zip(labels, toggles) {
            print(label.stringValue, label.frame, toggle.frame)
            precondition(view.bounds.contains(label.frame) && view.bounds.contains(toggle.frame))
            precondition(label.frame.maxX + 12 <= toggle.frame.minX)
            precondition(label.frame.width >= label.intrinsicContentSize.width - 1)
            precondition(abs(label.frame.midY - toggle.frame.midY) <= 2)
        }
        precondition(!labels[0].frame.intersects(labels[1].frame))
        precondition(!toggles[0].frame.intersects(toggles[1].frame))
        precondition(view.isFlipped ? labels[0].frame.midY < labels[1].frame.midY
                                   : labels[0].frame.midY > labels[1].frame.midY)
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        let file = URL(fileURLWithPath: ".build/layout/panel-\(iteration).png")
        try! rep.representation(using: .png, properties: [:])!.write(to: file)
        panel.close()
        iteration += 1
        if iteration == 2 { app.terminate(nil) }
        else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { testPanel() } }
    }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { testPanel() }
app.run()
