import AppKit
import PowerBridge

let arguments = CommandLine.arguments
if arguments.contains("--usb-worker") {
    exit(boltWorker())
}

if arguments.contains("--diagnose") || arguments.contains("--usb-test") {
    let mouse = Mouse()
    let power = PowerMonitor()
    print("IOKit power notifications:", power.start())
    print("Session:", currentSession(), "Display on:", displayIsOn())
    do {
        let target = try mouse.locate()
        print("Bolt USB registry ID: 0x" + String(target.id, radix: 16), "EVO80:", target.keyboardAvailable)
        let baseline = try mouse.remoteWake()
        print("USB remote wake:", baseline)
        if arguments.contains("--usb-test") {
            _ = try mouse.take()
            print("Bolt unconfigured. Restoring in 8 seconds.")
            fflush(stdout)
            Thread.sleep(forTimeInterval: 8)
            let result = mouse.release()
            for _ in 0..<25 {
                if (try? mouse.locate()) != nil { break }
                Thread.sleep(forTimeInterval: 0.1)
            }
            guard result == kIOReturnSuccess, try mouse.remoteWake() == baseline else {
                throw DeviceFailure("恢复失败，请重新插拔接收器", result)
            }
            print("Bolt resumed. Original wake state verified.")
        }
    } catch {
        print(error.localizedDescription)
        exit(1)
    }
    exit(0)
}

let app = NSApplication.shared
let controller = Controller()
app.setActivationPolicy(.accessory)
app.delegate = controller
app.run()
