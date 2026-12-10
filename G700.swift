import Foundation

// Three spare Z1 button bits encode five single-button states. Other nonzero
// transitions are blocked until all extra buttons are released.
struct G700ButtonDecoder {
    static let mask: UInt8 = 0xe0
    static let usages: [UInt8: UInt8] = [0x20:58, 0x40:59, 0x80:60, 0x60:61, 0xa0:62]
    private var active: UInt8?
    private var blocked = false
    mutating func update(_ buttons: UInt8) -> Set<UInt8> {
        let code = buttons & Self.mask
        if code == 0 { reset(); return [] }
        guard !blocked else { return [] }
        if let active = active {
            guard active == code else { blocked = true;self.active = nil;return [] }
        } else {
            guard Self.usages[code] != nil else { blocked = true;return [] }
            active = code
        }
        return [Self.usages[code]!]
    }
    mutating func reset() { active = nil;blocked = false }
    static func mouseOnly(_ report: MouseReport) -> MouseReport {
        MouseReport(buttons: report.buttons & ~mask, dx: report.dx, dy: report.dy, wheel: report.wheel)
    }
}
