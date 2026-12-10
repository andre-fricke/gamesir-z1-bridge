import Foundation
import IOKit.hid

final class Reader {
    var log: (String) -> Void = { print($0) }
    var incoming: [[UInt8]] = []
    let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    var device: IOHIDDevice!
    var index: UInt8 = 0
    var mode = "read"
    deinit { buffer.deallocate() }
    func transact(_ command: UInt8, _ register: UInt8, _ parameters: [UInt8] = []) -> [UInt8]? {
        precondition(command == 0x81 || command == 0x83 || (mode != "read" && command == 0x80 && (register == 0x0f || register == 0xa1)) || ((mode == "save" || mode == "restoreStored") && command == 0x82 && register == 0xa0), "Command not permitted")
        var bytes = [UInt8](repeating: 0, count: command == 0x82 ? 20 : 7)
        bytes[0] = command == 0x82 ? 0x11 : 0x10; bytes[1] = index; bytes[2] = command; bytes[3] = register
        for (i,p) in parameters.prefix(bytes.count-4).enumerated() { bytes[4+i] = p }
        incoming.removeAll()
        let rc = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(bytes[0]), bytes, bytes.count)
        guard rc == kIOReturnSuccess else { log(String(format: "Transport error 0x%08x", rc)); return nil }
        let deadline = Date().addingTimeInterval(command == 0x82 ? 3 : 1.5)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            if let reply = incoming.first(where: { $0.count >= 7 && (($0[2] == command && $0[3] == register) || ($0[2] == 0x8f && $0[3] == command && $0[4] == register)) }) {
                if command == 0x80 || command == 0x82 { log("Control reply: " + reply.map { String(format:"%02x",$0) }.joined(separator:" ")) }
                return reply
            }
        }
        log(String(format:"No reply to %02x/%02x", command, register))
        return nil
    }
    func failure(_ text: String) -> NSError { NSError(domain: "G700ReceiverSetup", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
    func checksum(_ data: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0xffff
        for byte in data {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 { crc = crc & 0x8000 != 0 ? (crc &<< 1) ^ 0x1021 : crc &<< 1 }
        }
        return crc
    }
    func memory(_ number: UInt8, count: Int = 512) throws -> [UInt8] {
        var bytes: [UInt8] = []
        for offset in stride(from:0,to:count,by:16) {
            guard let reply = transact(0x83,0xa2,[number,UInt8(offset/2),0]), reply.count >= 20, reply[2] == 0x83 else { throw failure("Read page failed") }
            bytes += reply[4..<20]
        }
        return bytes
    }
    func page(_ number: UInt8) throws -> [UInt8] {
        let bytes = try memory(number)
        guard checksum(Array(bytes[0..<510])) == UInt16(bytes[510]) << 8 | UInt16(bytes[511]) else { throw failure("Profile checksum mismatch") }
        return bytes
    }
    func sendRAM(_ bytes: [UInt8]) throws {
        guard [256,512].contains(bytes.count), let reset = transact(0x80,0xa1,[1,0,0]), reset[2] == 0x80 else { throw failure("RAM upload unavailable") }
        var offset = 0; var chunk: UInt8 = 0
        while offset < bytes.count {
            var packet: [UInt8] = [0x11,index,offset == 0 ? 0x92 : 0x93,chunk]
            if offset == 0 { packet += [1,0,0,0,0,UInt8(bytes.count >> 8),UInt8(bytes.count & 255),0,0] } // RAM page 0, byte offset 0, 512 bytes.
            let count = min(20-packet.count, bytes.count-offset)
            packet += bytes[offset..<offset+count]
            packet += [UInt8](repeating:0,count:20-packet.count)
            incoming.removeAll()
            let result = IOHIDDeviceSetReport(device,kIOHIDReportTypeOutput,0x11,packet,packet.count)
            guard result == kIOReturnSuccess else { throw failure("RAM upload transport failed") }
            let deadline = Date().addingTimeInterval(1)
            var ack = false
            while Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
                if incoming.contains(where: { $0.count >= 5 && $0[2] == 0x50 && $0[4] == chunk }) { ack = true; break }
            }
            guard ack else { throw failure("RAM chunk not acknowledged") }
            offset += count; chunk &+= 1
        }
    }
    func testRAM(current: [UInt8]) throws {
        guard Array(current[4...6]) == [0,0,0] else { throw failure("Only the backed-up stored profile 1 can be tested") }
        let root = URL(fileURLWithPath:"/Users/mainuser/git/gamesir-z1-bridge/G700ReceiverSetup/backups")
        let backup = Array(try Data(contentsOf: root.appendingPathComponent("page-2.bin")))
        let original = try page(2)
        guard original == backup else { throw failure("Current profile differs from backup; no change made") }
        var bytes = original
        for slot in 0..<5 {
            let matches = (0..<13).filter { Array(bytes[35+$0*3..<38+$0*3]) == [0x82,0,UInt8(58+slot)] }
            guard matches.count == 1 else { throw failure("F-key assignment is not unique") }
            let offset = 35+matches[0]*3
            let mask = [UInt16(0x20),0x40,0x80,0x60,0xa0][slot]
            bytes.replaceSubrange(offset..<offset+3,with:[0x81,UInt8(mask & 255),UInt8(mask >> 8)])
            log("RAM test: physical G\(matches[0]+1) → mouse button \(slot+6)")
        }
        let crc = checksum(Array(bytes[0..<510])); bytes[510] = UInt8(crc >> 8);bytes[511] = UInt8(crc & 255)
        let snapshot = root.appendingPathComponent("original-active-profile.bin")
        if FileManager.default.fileExists(atPath:snapshot.path) {
            guard try Data(contentsOf:snapshot) == Data(original) else { throw failure("Original backup differs; no change made") }
        } else { try Data(original).write(to:snapshot,options:.withoutOverwriting) }
        try Data(bytes).write(to:root.appendingPathComponent("test-profile.bin"))
        try sendRAM(bytes)
        guard try page(0) == bytes else { throw failure("RAM readback differs; stored profile remains unchanged") }
        let activation = transact(0x80,0x0f,[1,0,0])
        let check = transact(0x81,0x0f)
        log("Profile after activation: " + (check?.map {String(format:"%02x",$0)}.joined(separator:" ") ?? "no reply"))
        guard activation?[2] == 0x80 else { throw failure("Temporary profile activation command failed") }
        log("Temporary mapping uploaded and activation acknowledged. Profile index may still show 0; verify actual buttons. Unplugging the receiver resets this test. No flash writes.")
    }
    func mappedProfile(_ original: [UInt8], masks: [UInt16] = [0x20,0x40,0x80,0x60,0xa0]) throws -> [UInt8] {
        guard masks.count == 5, Set(masks).count == 5, original.count == 512,
              checksum(Array(original.prefix(510))) == (UInt16(original[510]) << 8 | UInt16(original[511])) else { throw failure("Invalid original profile backup") }
        var result = original
        for slot in 0..<5 {
            let matches = (0..<13).filter { Array(original[35+$0*3..<38+$0*3]) == [0x82,0,UInt8(58+slot)] }
            guard matches.count == 1 else { throw failure("Original F1–F5 assignments are not unique") }
            let offset = 35+matches[0]*3
            let mask = masks[slot]
            result.replaceSubrange(offset..<offset+3, with:[0x81,UInt8(mask & 255),UInt8(mask >> 8)])
        }
        let crc = checksum(Array(result.prefix(510)))
        result[510] = UInt8(crc >> 8);result[511] = UInt8(crc & 255)
        return result
    }
    func control(_ command: UInt8, _ register: UInt8, _ parameters: [UInt8]) throws {
        guard let reply = transact(command,register,parameters), reply[2] == command else { throw failure("Device rejected control command; see response above") }
    }
    func writeStored(_ bytes: [UInt8]) throws {
        // Same two-stage RAM → flash sequence used by libratbag's G700 driver.
        try control(0x80,0x0f,[0xff,0,0])
        try sendRAM(Array(bytes.prefix(256)))
        guard try memory(0,count:256) == Array(bytes.prefix(256)) else { throw failure("First RAM half verification failed; flash not erased") }
        try control(0x82,0xa0,[2,0,0,0,0,0,2,0,0,0,0,0])
        try control(0x82,0xa0,[3,0,0,0,0,0,2,0,0,0,1,0])
        try sendRAM(Array(bytes.suffix(256)))
        guard try memory(0,count:256) == Array(bytes.suffix(256)) else { throw failure("Second RAM half verification failed") }
        try control(0x82,0xa0,[3,0,0,0,0,0,2,128,0,0,1,0])
        guard try page(2) == bytes else { throw failure("Stored profile readback verification failed") }
        try control(0x80,0x0f,[0,0,0])
        guard let current = transact(0x81,0x0f), Array(current[4...6]) == [0,0,0] else { throw failure("Stored profile selection could not be verified") }
    }
    func saveStored(restore: Bool) throws {
        let root = URL(fileURLWithPath:"/Users/mainuser/git/gamesir-z1-bridge/G700ReceiverSetup/backups")
        let original = Array(try Data(contentsOf:root.appendingPathComponent("page-2.bin")))
        let mapped = try mappedProfile(original)
        let legacy = try mappedProfile(original,masks:[0x20,0x40,0x80,0x100,0x200])
        let directory = try page(1)
        guard Array(directory.prefix(3)) == [2,0,1], directory[3] == 0xff else { throw failure("Unexpected profile directory; no write allowed") }
        let current = try? page(2)
        guard restore || current == original || current == mapped || current == legacy else { throw failure("Mouse profile changed since backup; no write allowed") }
        let target = restore ? original : mapped
        if current == target {
            try control(0x80,0x0f,[0,0,0])
            log("Requested stored profile already matches and was selected.");return
        }
        log(restore ? "Restoring original stored profile from verified backup…" : "Saving five single-button codes for the former F1–F5 keys. Back/Forward unchanged…")
        do {
            try writeStored(target)
        } catch {
            log("Write failed: \(error.localizedDescription). Attempting original-profile recovery…")
            do { try writeStored(original);log("Original stored profile recovered and verified.") }
            catch { log("RECOVERY NEEDED: keep receiver connected. Restore Stored Profile can retry from the original backup. \(error.localizedDescription)") }
            throw failure("Stored profile operation failed; check recovery status above")
        }
        log(restore ? "Original stored profile restored; all 512 bytes and CRC verified." : "Stored test profile saved; all 512 bytes and CRC verified. Receiver can now be unplugged. Back/Forward unchanged.")
    }

    func run() throws {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey:1133,kIOHIDProductIDKey:50481] as CFDictionary)
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        guard let found = devices.first(where: { (IOHIDDeviceGetProperty($0, kIOHIDMaxOutputReportSizeKey as CFString) as? NSNumber)?.intValue ?? 0 >= 7 }) else {
            log("Receiver c531 not directly connected to this Mac."); return
        }
        device = found
        let rc = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        log(String(format:"Open receiver: 0x%08x",rc))
        guard rc == kIOReturnSuccess else { return }
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, { context, result, sender, type, reportID, report, length in
            guard let context = context, reportID == 0x10 || reportID == 0x11 else { return }
            let reader = Unmanaged<Reader>.fromOpaque(context).takeUnretainedValue()
            var bytes = Array(UnsafeBufferPointer(start: report, count: length))
            if bytes.first != UInt8(reportID) { bytes.insert(UInt8(reportID),at:0) }
            reader.incoming.append(bytes)
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        defer {
            IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        if mode == "save" || mode == "restoreStored" {
            index = 1
            guard let reply = transact(0x81,0x0f), reply[2] == 0x81 else { throw failure("Mouse is not responding; move it and retry") }
            try saveStored(restore:mode == "restoreStored");return
        }
        for candidate: UInt8 in [1,0,0xff] {
            index = candidate
            let reply = transact(0x81, 0x0f)
            log(String(format:"Profile query index %02x: ",candidate) + (reply?.map {String(format:"%02x",$0)}.joined(separator:" ") ?? "no reply"))
            if let reply = reply, reply[2] == 0x81 {
                if mode == "ram" { try testRAM(current: reply); return }
                if mode == "restore" {
                    guard let reply = transact(0x80, 0x0f, [0,0,0]), reply[2] == 0x80,
                          let check = transact(0x81, 0x0f), Array(check[4...6]) == [0,0,0] else { throw failure("Original profile could not be restored") }
                    log("Original stored profile 1 restored. No flash writes."); return
                }
                let root = URL(fileURLWithPath:"/Users/mainuser/git/gamesir-z1-bridge/G700ReceiverSetup/backups")
                if !FileManager.default.fileExists(atPath:root.appendingPathComponent("current-profile.bin").path) { try Data(reply).write(to: root.appendingPathComponent("current-profile.bin"),options:.withoutOverwriting) }
                for page: UInt8 in [1,2,3,4,5,6] {
                    var data = Data()
                    for offset in stride(from:0,to:512,by:16) {
                        guard let packet = transact(0x83,0xa2,[page, UInt8(offset/2),0]), packet.count >= 20, packet[2] == 0x83 else {
                            log("Memory read unavailable at page \(page). No settings changed."); return
                        }
                        data.append(contentsOf:packet[4..<20])
                    }
                    let destination = root.appendingPathComponent("page-\(page).bin")
                    if FileManager.default.fileExists(atPath:destination.path) { log("Original backup page \(page) retained.") }
                    else { try data.write(to:destination,options:.withoutOverwriting) }
                    log("Backed up page \(page), \(data.count) bytes")
                }
                return
            }
        }
        log("No supported profile response. No settings changed.")
    }
}
