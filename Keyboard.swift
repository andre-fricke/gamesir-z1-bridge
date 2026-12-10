import Foundation
import CoreGraphics

struct KeyReport: Equatable {
    let keys: Set<UInt8>
    let modifiers: UInt8
    // Only the observed 18-byte FFE2 keyboard packet is accepted.
    static func decode(_ data: Data) -> KeyReport? {
        let b = Array(data)
        guard b.count == 18, b[0] == 0xa5, b[1] == 0x12, b[2] == 1,
              b.dropLast().reduce(UInt8(0), { $0 &+ $1 }) == b[17] else { return nil }
        let keys = Set(b[10...15].filter { $0 != 0 })
        guard !keys.contains(where: { $0 <= 3 }) else { return nil }
        return KeyReport(keys: keys, modifiers: b[9])
    }
}

struct GKeyBindings {
    static let destinations: [UInt8] = [36, 37, 38, 39] // 7, 8, 9, 0
    var sources: [UInt8?] = [nil, nil, nil, nil]
    func translate(_ keys: Set<UInt8>) -> Set<UInt8> {
        Set(keys.map { key in
            if let slot = sources.firstIndex(where: { $0 == key }) { return Self.destinations[slot] }
            return key
        })
    }
    mutating func learn(slot: Int, usage: UInt8) -> Bool {
        guard (0..<4).contains(slot), usage > 3, usage < 224,
              !sources.enumerated().contains(where: { $0.offset != slot && $0.element == usage }) else { return false }
        sources[slot] = usage; return true
    }
    static let storageKey = "gamesir.z1.g-key-bindings.v1"
    static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let sources = try? JSONDecoder().decode([UInt8?].self, from: data), sources.count == 4 else { return Self() }
        var result = Self()
        for (i, source) in sources.enumerated() {
            if let source = source, !result.learn(slot: i, usage: source) { return Self() }
        }
        return result
    }
    func save() {
        if let data = try? JSONEncoder().encode(sources) { UserDefaults.standard.set(data, forKey: Self.storageKey) }
    }
}

final class KeyboardOutput {
    var bindings = GKeyBindings.load()
    // USB HID usages -> macOS physical keycodes. The active macOS layout applies.
    static let map: [UInt8: CGKeyCode] = [
        4:0,5:11,6:8,7:2,8:14,9:3,10:5,11:4,12:34,13:38,14:40,15:37,16:46,
        17:45,18:31,19:35,20:12,21:15,22:1,23:17,24:32,25:9,26:13,27:7,28:16,29:6,
        30:18,31:19,32:20,33:21,34:23,35:22,36:26,37:28,38:25,39:29,
        40:36,41:53,42:51,43:48,44:49,45:27,46:24,47:33,48:30,49:42,
        50:10,51:41,52:39,53:50,54:43,55:47,56:44,57:57,
        58:122,59:120,60:99,61:118,62:96,63:97,64:98,65:100,66:101,67:109,68:103,69:111,
        73:114,74:115,75:116,76:117,77:119,78:121,79:124,80:123,81:125,82:126,100:10
    ]
    private var held = Set<UInt8>()
    private var modifiers: UInt8 = 0
    private static let modifierCodes: [CGKeyCode] = [59,56,58,55,62,60,61,54]
    private let source = CGEventSource(stateID: .privateState)
    private(set) var enabled = false
    var onMessage: ((String) -> Void)?
    func enable() -> Bool {
        guard CGPreflightPostEventAccess() else { return false }
        enabled = true; return true
    }
    func disable() { releaseAll(); enabled = false }
    func apply(_ report: KeyReport, additionalKeys: Set<UInt8> = []) {
        guard enabled else { return }
        let next = Set(KeySourceUnion.combine(keyboard:report.keys, additional:additionalKeys, bindings:bindings).filter { Self.map[$0] != nil })
        for key in held.subtracting(next).sorted() { emit(key, down: false) }
        setModifiers(report.modifiers)
        for key in next.subtracting(held).sorted() { emit(key, down: true) }
        held = next
    }
    func releaseAll() {
        for key in held.sorted() { emit(key, down: false) }
        held.removeAll()
        setModifiers(0)
    }
    private func flags() -> CGEventFlags {
        var result: CGEventFlags = []
        if modifiers & 0x11 != 0 { result.insert(.maskControl) }
        if modifiers & 0x22 != 0 { result.insert(.maskShift) }
        if modifiers & 0x44 != 0 { result.insert(.maskAlternate) }
        if modifiers & 0x88 != 0 { result.insert(.maskCommand) }
        return result
    }
    var outputFlags: CGEventFlags { flags() }
    private func setModifiers(_ next: UInt8) {
        for i in 0..<8 where (modifiers ^ next) & (1 << i) != 0 {
            let down = next & (1 << i) != 0
            if down { modifiers |= 1 << i } else { modifiers &= ~(1 << i) }
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: Self.modifierCodes[i], keyDown: down) else { continue }
            event.flags = flags()
            event.setIntegerValueField(.eventSourceUserData, value: 0x47535a31)
            event.post(tap: .cghidEventTap)
            onMessage?("MODIFIER bit=\(i) \(down ? "down" : "up")")
        }
    }
    private func emit(_ usage: UInt8, down: Bool) {
        guard let code = Self.map[usage], let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
        event.flags = flags()
        event.setIntegerValueField(.eventSourceUserData, value: 0x47535a31)
        event.post(tap: .cghidEventTap)
        onMessage?("KEY usage=\(usage) mac=\(code) \(down ? "down" : "up")")
    }
}

struct KeySourceUnion {
    static func combine(keyboard: Set<UInt8>, additional: Set<UInt8>, bindings: GKeyBindings) -> Set<UInt8> {
        bindings.translate(keyboard).union(additional)
    }
}
