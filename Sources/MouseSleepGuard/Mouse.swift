import Foundation
import IOKit.hid
import PowerBridge
import GuardCore

struct DeviceFailure: LocalizedError {
    let message: String
    let code: IOReturn?

    init(_ message: String, _ code: IOReturn? = nil) {
        self.message = message
        self.code = code
    }

    var errorDescription: String? {
        guard let code else { return message }
        return message + String(format: " (0x%08x)", code)
    }
}

final class Mouse {
    private var channel: Int32 = -1

    private func property(_ entry: io_service_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, nil, 0)?.takeRetainedValue()
    }

    // Only examine metadata. Confirm that the EVO80 keyboard has an independent
    // connection before we suspend the entire Bolt receiver.
    struct Target {
        let id: UInt64
        let keyboardAvailable: Bool
    }

    func locate() throws -> Target {
        var iterator: io_iterator_t = 0
        let status = IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDDevice"), &iterator)
        guard status == KERN_SUCCESS else { throw DeviceFailure("无法查询 HID 设备", status) }
        defer { IOObjectRelease(iterator) }
        var result: UInt64?
        var keyboardAvailable = false
        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }
            guard let vendor = property(service, kIOHIDVendorIDKey) as? Int, [0x046d, 0x36b0].contains(vendor),
                  let product = property(service, kIOHIDProductIDKey) as? Int,
                  let page = property(service, kIOHIDPrimaryUsagePageKey) as? Int,
                  let usage = property(service, kIOHIDPrimaryUsageKey) as? Int,
                  let transport = property(service, kIOHIDTransportKey) as? String,
                  let pairs = property(service, kIOHIDDeviceUsagePairsKey) as? [[String: Int]] else { continue }
            if vendor == 0x36b0 && product == 0x3002 && transport == "USB" && page == 1 && usage == 6 {
                keyboardAvailable = true
            }
            let keyboard = pairs.contains { pair in
                pair["DeviceUsagePage"] == 7 ||
                    (pair["DeviceUsagePage"] == 1 && [6, 7].contains(pair["DeviceUsage"] ?? -1))
            }
            guard HIDIdentity(vendor, product, page, usage, transport: transport,
                              includesKeyboard: keyboard).isBoltMouse else { continue }
            guard result == nil else { throw DeviceFailure("检测到多个罗技接收器，已跳过") }
            // Walk to the physical device. Never act on an interface, hub or sibling.
            var parent = service
            IOObjectRetain(parent)
            defer { IOObjectRelease(parent) }
            while IOObjectConformsTo(parent, "IOUSBHostDevice") == 0 {
                var next: io_registry_entry_t = 0
                guard IORegistryEntryGetParentEntry(parent, kIOServicePlane, &next) == KERN_SUCCESS else {
                    throw DeviceFailure("找不到鼠标的 USB 接收器")
                }
                IOObjectRelease(parent)
                parent = next
            }
            var id: UInt64 = 0
            guard property(parent, "idVendor") as? Int == 0x046d,
                  property(parent, "idProduct") as? Int == 0xc548,
                  IORegistryEntryGetRegistryEntryID(parent, &id) == KERN_SUCCESS else {
                throw DeviceFailure("接收器型号不符，已跳过")
            }
            result = id
        }
        guard let result else { throw DeviceFailure("未找到罗技 Bolt 鼠标接口") }
        return Target(id: result, keyboardAvailable: keyboardAvailable)
    }

    private func withReceiver<T>(_ target: Target, _ action: (io_service_t) throws -> T) throws -> T {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(target.id))
        guard service != 0 else { throw DeviceFailure("接收器已移除") }
        defer { IOObjectRelease(service) }
        return try action(service)
    }

    func remoteWake() throws -> Bool {
        try withReceiver(locate()) { service in
            var enabled = false
            let code = boltRemoteWake(service, &enabled)
            guard code == kIOReturnSuccess else { throw DeviceFailure("无法读取 USB 唤醒状态", code) }
            return enabled
        }
    }

    func take() throws -> UInt64 {
        guard channel < 0, let executable = Bundle.main.executablePath else {
            throw DeviceFailure("无法启动 USB 保护")
        }
        let target = try locate()
        guard target.keyboardAvailable else { throw DeviceFailure("未找到独立的 EVO80 USB 键盘，已跳过") }
        let code = try withReceiver(target) { boltStart(executable, $0, &channel) }
        guard code == kIOReturnSuccess else { throw DeviceFailure("暂停 Bolt 失败", code) }
        return target.id
    }

    @discardableResult
    func release() -> IOReturn {
        guard channel >= 0 else { return kIOReturnSuccess }
        defer { channel = -1 }
        return boltStop(channel)
    }

    deinit { release() }
}
