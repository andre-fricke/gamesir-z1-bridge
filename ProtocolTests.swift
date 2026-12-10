import Foundation

@main struct ProtocolTests {
    static func main() throws {
        let source = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
        var reports: [KeyReport] = []
        for line in source.components(separatedBy: "\n") where line.contains("/FFE2 [a5") {
            let hex = line.components(separatedBy: "[")[1].components(separatedBy: "]")[0]
            let data = Data(hex.split(separator: " ").map { UInt8($0, radix: 16)! })
            guard let report = KeyReport.decode(data) else { fatalError("Real hardware packet rejected: \(line)") }
            reports.append(report)
            var corrupt = data; corrupt[17] ^= 1
            precondition(KeyReport.decode(corrupt) == nil)
            precondition(KeyReport.decode(data.dropLast()) == nil)
        }
        precondition(reports.count >= 18)
        for key: UInt8 in [4,26,30,44] { precondition(reports.contains { $0.keys == [key] && $0.modifiers == 0 }) }
        for modifier: UInt8 in [1,2,4] { precondition(reports.contains { $0.keys.isEmpty && $0.modifiers == modifier }) }
        precondition(reports.contains { $0.keys == [4,26] })
        precondition(reports.last == KeyReport(keys: [], modifiers: 0))
        precondition(KeyReport.decode(Data(repeating: 0, count: 20)) == nil)
        var rollover = [UInt8](repeating: 0, count: 18)
        rollover[0] = 0xa5; rollover[1] = 0x12; rollover[2] = 1; rollover[10] = 1
        rollover[17] = rollover.dropLast().reduce(0, &+)
        precondition(KeyReport.decode(Data(rollover)) == nil)
        var bindings = GKeyBindings()
        for (slot, usage) in [UInt8(73), 74, 75, 78].enumerated() {
            precondition(bindings.learn(slot: slot, usage: usage))
        }
        precondition(bindings.translate([73,74,75,78]) == [36,37,38,39])
        precondition(bindings.translate([4,26,73]) == [4,26,36])
        precondition(bindings.translate([73,36]) == [36]) // Two sources for one held output.
        precondition(!bindings.learn(slot: 1, usage: 73))
        precondition(!bindings.learn(slot: 0, usage: 1))
        precondition(!bindings.learn(slot: 4, usage: 80))
        precondition(bindings.translate([]).isEmpty)
        precondition(bindings.learn(slot: 0, usage: 80))
        precondition(bindings.translate([73,80]) == [73,36]) // Previous source restored.
        print("PASS: \(reports.count) real packets; A/W/1/Space, modifiers, W+A, release, checksum, truncation, rollover; no keyboard events emitted.")
        print("PASS: G1–G4 mapping, simultaneous keys, overlapping output, duplicate rejection, invalid sources, relearning, release.")
    }
}
