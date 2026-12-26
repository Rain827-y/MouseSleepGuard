import XCTest
@testable import GuardCore

final class TargetTests: XCTestCase {
    func testTarget() {
        XCTAssertTrue(HIDIdentity(0x46d, 0xc548, 1, 2, transport: "USB", includesKeyboard: false).isBoltMouse)
        for (vendor, product, page, usage) in [(0x36b0, 0x3002, 1, 2), (0x36b0, 0x3002, 1, 6),
                                              (0x46d, 0xc548, 1, 6), (0x46d, 0xc548, 13, 5),
                                              (0x46d, 0xc548, 65280, 1), (0x46d, 0xc549, 1, 2)] {
            XCTAssertFalse(HIDIdentity(vendor, product, page, usage, transport: "USB", includesKeyboard: false).isBoltMouse)
        }
        XCTAssertFalse(HIDIdentity(0x46d, 0xc548, 1, 2, transport: "USB", includesKeyboard: true).isBoltMouse)
        XCTAssertFalse(HIDIdentity(0x46d, 0xc548, 1, 2, transport: "Bluetooth", includesKeyboard: false).isBoltMouse)
    }
}
