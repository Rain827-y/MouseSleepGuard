public struct HIDIdentity {
    public let vendor, product, page, usage: Int
    public let transport: String
    public let includesKeyboard: Bool

    public init(_ vendor: Int, _ product: Int, _ page: Int, _ usage: Int,
                transport: String, includesKeyboard: Bool) {
        self.vendor = vendor
        self.product = product
        self.page = page
        self.usage = usage
        self.transport = transport
        self.includesKeyboard = includesKeyboard
    }

    public var isBoltMouse: Bool {
        vendor == 0x046d && product == 0xc548 && transport == "USB" &&
        page == 1 && usage == 2 && !includesKeyboard
    }
}
