import Foundation

@main struct MouseProtocolTests {
    static func main() throws {
        let source = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
        var reports: [MouseReport] = []
        for line in source.components(separatedBy: "\n") where line.contains("FFE2 [") {
            let hex = line.components(separatedBy: "[")[1].components(separatedBy: "]")[0]
            let data = Data(hex.split(separator: " ").map { UInt8($0, radix: 16)! })
            guard let report = MouseReport.decode(data) else { fatalError("Hardware packet rejected: \(line)") }
            reports.append(report)
            var corrupt = data; corrupt[17] ^= 1
            precondition(MouseReport.decode(corrupt) == nil)
            precondition(MouseReport.decode(data.dropLast()) == nil)
        }
        precondition(reports.count > 10)
        precondition(reports.contains { $0.dx > 0 && $0.dy == 0 })
        precondition(reports.contains { $0.dx < 0 })
        precondition(reports.contains { $0.dy > 0 })
        precondition(reports.contains { $0.dy < 0 })
        for button: UInt8 in [1,2,4] { precondition(reports.contains { $0.buttons == button }) }
        precondition(reports.contains { $0.wheel == 1 })
        precondition(reports.contains { $0.wheel == -1 })
        var state = MouseState()
        precondition(state.update(MouseReport(buttons: 1, dx: 4, dy: -2, wheel: 0)) == [.button(0,true), .move(4,-2,1)])
        precondition(state.update(MouseReport(buttons: 1, dx: 4, dy: -2, wheel: 0)) == [.move(4,-2,1)])
        precondition(state.update(MouseReport(buttons: 5, dx: 0, dy: 0, wheel: -1)) == [.button(2,true), .scroll(-1)])
        precondition(state.release() == [.button(0,false), .button(2,false)])
        precondition(state.release().isEmpty)
        precondition(state.update(MouseReport(buttons: 0x80, dx: 0, dy: 0, wheel: 0)) == [.button(7,true)])
        precondition(state.release() == [.button(7,false)])
        // Signed big-endian axis limits and independent keyboard parsing.
        var packet: [UInt8] = [0xa5,18,1,2,0x80,0,0x7f,0xff,0xff,2,4,0,0,0,0,0,0,0]
        packet[17] = packet.dropLast().reduce(0, &+)
        let data = Data(packet)
        precondition(MouseReport.decode(data) == MouseReport(buttons: 2, dx: .min, dy: .max, wheel: -1))
        precondition(KeyReport.decode(data) == KeyReport(keys: [4], modifiers: 2))
        print("PASS: \(reports.count) real G700 mouse packets; signed axes, buttons, scroll, checksum and truncation.")
        print("PASS: drag, repeated relative motion, simultaneous buttons, release on stop, extra button bit and keyboard coexistence; no mouse events emitted.")
    }
}
