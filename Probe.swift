import Cocoa
import CoreBluetooth

final class Probe: NSObject, NSApplicationDelegate, CBCentralManagerDelegate, CBPeripheralDelegate {
    var window: NSWindow!
    var output: NSTextView!
    var central: CBCentralManager!
    var target: CBPeripheral?
    var scanTimer: Timer?
    var stopped = false
    var lines: [String] = []
    let keyboard = KeyboardOutput()
    let mouse = MouseOutput()
    var g700Decoder = G700ButtonDecoder()
    var g700Enabled = UserDefaults.standard.object(forKey:"gamesir.z1.g700-fkeys.v1") as? Bool ?? true
    var mouseButton: NSButton!
    var mouseBaseline = false
    var logTimer: Timer?
    var logDirty = false
    var enableButton: NSButton!
    var hasBaseline = false
    var learnButtons: [NSButton] = []
    var learningSlot: Int?
    var learningBaseline = false
    var learningTimer: Timer?
    let logURL = URL(fileURLWithPath: "/private/tmp/gamesir-z1-probe.log")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit GameSir Z1 Bridge", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let item = NSMenuItem(); item.submenu = appMenu; menu.addItem(item)
        NSApp.mainMenu = menu
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "GameSir Z1 — Bluetooth Bridge"
        let content = window.contentView!
        let instructions = NSTextField(wrappingLabelWithString: "Connect / Retry → Enable Keyboard und/oder Enable Mouse. Vor dem Start alle Tasten loslassen. G700 F1–F5 benötigt Enable Keyboard. Zusatztasten einzeln drücken. Disconnect stoppt alle Ausgaben.")
        instructions.frame = NSRect(x: 16, y: 536, width: 868, height: 48)
        instructions.autoresizingMask = [.width, .minYMargin]; content.addSubview(instructions)
        let connect = NSButton(title: "Connect / Retry", target: self, action: #selector(start))
        connect.frame = NSRect(x: 16, y: 496, width: 155, height: 30); connect.autoresizingMask = [.minYMargin]; content.addSubview(connect)
        let stop = NSButton(title: "Disconnect", target: self, action: #selector(disconnect))
        stop.frame = NSRect(x: 185, y: 496, width: 120, height: 30); stop.autoresizingMask = [.minYMargin]; content.addSubview(stop)
        enableButton = NSButton(title: "Enable Keyboard", target: self, action: #selector(toggleKeyboard))
        enableButton.frame = NSRect(x: 325, y: 496, width: 180, height: 30); enableButton.autoresizingMask = [.minYMargin]; content.addSubview(enableButton)
        mouseButton = NSButton(title: "Enable Mouse", target: self, action: #selector(toggleMouse))
        mouseButton.frame = NSRect(x: 695, y: 496, width: 170, height: 30)
        mouseButton.autoresizingMask = [.minYMargin]; content.addSubview(mouseButton)
        let reset = NSButton(title: "Reset G Keys", target: self, action: #selector(resetGKeys))
        reset.frame = NSRect(x: 525, y: 496, width: 150, height: 30); reset.autoresizingMask = [.minYMargin]; content.addSubview(reset)
        for i in 0..<4 {
            let button = NSButton(title: "", target: self, action: #selector(learnGKey(_:)))
            button.tag = i; button.frame = NSRect(x: 16 + i * 215, y: 456, width: 208, height: 30)
            button.autoresizingMask = [.minYMargin]; content.addSubview(button); learnButtons.append(button)
        }
        let g700 = NSButton(checkboxWithTitle:"G700 F1–F5 (single extra button at a time)",target:self,action:#selector(toggleG700(_:)))
        g700.state = g700Enabled ? .on : .off
        g700.frame = NSRect(x:16,y:414,width:650,height:28);g700.autoresizingMask = [.minYMargin];content.addSubview(g700)
        refreshGButtons()
        let scroll = NSScrollView(frame: NSRect(x: 16, y: 16, width: 868, height: 388))
        scroll.autoresizingMask = [.width, .height]; scroll.hasVerticalScroller = true
        output = NSTextView(frame: scroll.bounds); output.isEditable = false
        output.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        output.autoresizingMask = [.width]; output.isVerticallyResizable = true
        output.textContainer?.widthTracksTextView = true
        scroll.documentView = output; content.addSubview(scroll)
        window.center(); window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        keyboard.onMessage = { [weak self] in self?.log($0) }
        mouse.keyboardFlags = { [weak self] in self?.keyboard.outputFlags ?? [] }
        logTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.flushLog() }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(sleeping), name: NSWorkspace.willSleepNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(sleeping), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        log("Bereit. Ausgabe startet deaktiviert. Log: \(logURL.path). Keine Firmware- oder Konfigurationsbefehle.")
    }

    @objc func toggleG700(_ sender: NSButton) {
        stopOutputs();g700Enabled = sender.state == .on
        UserDefaults.standard.set(g700Enabled,forKey:"gamesir.z1.g700-fkeys.v1")
        log("G700 F1–F5 \(g700Enabled ? "aktiviert" : "deaktiviert"). Ausgaben erneut einschalten; alle Zusatztasten vorher loslassen.")
    }
    func refreshGButtons() {
        let labels = ["7", "8", "9", "0"]
        for (i, button) in learnButtons.enumerated() {
            let status = keyboard.bindings.sources[i].map { "Code \($0)" } ?? "not set"
            button.title = "Learn G\(i + 1) → \(labels[i]) (\(status))"
        }
    }
    func cancelLearning() {
        learningTimer?.invalidate(); learningTimer = nil; learningSlot = nil; learningBaseline = false
    }
    @objc func learnGKey(_ sender: NSButton) {
        guard target?.state == .connected else { log("Zum Lernen zuerst Connect / Retry wählen."); return }
        cancelLearning(); stopOutputs(); learningSlot = sender.tag
        log("LEARN G\(sender.tag + 1): Alle Z1-Tasten loslassen. Dann NUR diese G-Taste zweimal kurz drücken und loslassen. Der erste Loslasszustand startet die Erkennung.")
        learningTimer = Timer.scheduledTimer(withTimeInterval: 25, repeats: false) { [weak self] _ in
            self?.cancelLearning(); self?.log("Lernen abgebrochen: Zeit abgelaufen. Belegung unverändert.")
        }
    }
    @objc func resetGKeys() {
        cancelLearning(); stopOutputs(); keyboard.bindings = GKeyBindings(); keyboard.bindings.save(); refreshGButtons()
        log("G-Tasten-Zuordnungen zurückgesetzt. Tastenausgabe deaktiviert.")
    }
    func learn(_ report: KeyReport) {
        guard let slot = learningSlot else { return }
        if !learningBaseline {
            if report.keys.isEmpty && report.modifiers == 0 { learningBaseline = true; log("LEARN: Jetzt G\(slot + 1) drücken.") }
            return
        }
        guard !report.keys.isEmpty || report.modifiers != 0 else { return }
        guard report.modifiers == 0, report.keys.count == 1, let usage = report.keys.first else {
            cancelLearning(); log("Lernen abgebrochen: Bitte nur eine G-Taste ohne Modifier drücken."); return
        }
        if keyboard.bindings.learn(slot: slot, usage: usage) {
            keyboard.bindings.save(); refreshGButtons()
            log("Gespeichert: G\(slot + 1), Code \(usage) → \(["7", "8", "9", "0"][slot]). Ausgabe mit Enable Keyboard wieder einschalten.")
        } else { log("Nicht gespeichert: Code ist bereits einer anderen G-Taste zugeordnet oder ungültig.") }
        cancelLearning()
    }

    @objc func sleeping() { cancelLearning(); stopOutputs(); log("Ruhezustand: Tastenausgabe gestoppt.") }
    func stopKeyboard() { g700Decoder.reset();keyboard.disable(); enableButton.title = "Enable Keyboard"; hasBaseline = false }
    func stopMouse() { mouse.disable(); mouseButton.title = "Enable Mouse"; mouseBaseline = false }
    func stopOutputs() { stopMouse(); stopKeyboard() }
    @objc func toggleMouse() {
        cancelLearning()
        if mouse.enabled { stopMouse(); log("Mausausgabe deaktiviert."); return }
        guard target?.state == .connected else { log("Zuerst Connect / Retry wählen."); return }
        guard mouse.enable() else {
            log("Freigabe für Mausausgabe fehlt. App unter System Settings → Privacy & Security → Device Control and Data Access erlauben.")
            _ = CGRequestPostEventAccess(); return
        }
        mouseBaseline = false; mouseButton.title = "Disable Mouse"
        log("Mausausgabe bereit: Alle Maustasten loslassen und Maus kurz bewegen. Der erste freie Report schaltet die Ausgabe frei.")
    }
    @objc func toggleKeyboard() {
        cancelLearning()
        if keyboard.enabled { stopKeyboard(); log("Tastenausgabe deaktiviert."); return }
        guard target?.state == .connected else { log("Zuerst Connect / Retry wählen."); return }
        guard keyboard.enable() else {
            log("Freigabe fehlt. In System Settings → Privacy & Security → Device Control and Data Access bzw. Accessibility diese App erlauben, danach erneut Enable Keyboard.")
            _ = CGRequestPostEventAccess(); return
        }
        g700Decoder.reset();hasBaseline = false; enableButton.title = "Disable Keyboard"
        log("Tastenausgabe bereit. Zum Freischalten alle Z1-Tasten loslassen oder eine Taste kurz drücken und loslassen.")
    }

    func log(_ text: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(text)"
        lines.append(line); if lines.count > 1200 { lines.removeFirst(200) }
        logDirty = true
    }
    func flushLog() {
        guard logDirty else { return }; logDirty = false
        output.string = lines.joined(separator: "\n") + "\n"
        output.scrollToEndOfDocument(nil)
        try? output.string.write(to: logURL, atomically: true, encoding: .utf8)
    }
    @objc func start() {
        stopped = false
        if central == nil { central = CBCentralManager(delegate: self, queue: .main) }
        else if central.state == .poweredOn { find() }
        else { log("Bluetooth-Status: \(central.state.rawValue), Freigabe: \(CBCentralManager.authorization.rawValue)") }
    }
    @objc func disconnect() {
        cancelLearning()
        stopOutputs()
        stopped = true; scanTimer?.invalidate(); central?.stopScan()
        if let p = target { central.cancelPeripheralConnection(p) }
        target = nil; log("Diagnose gestoppt.")
    }
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        log("Bluetooth-Status: \(central.state.rawValue), Freigabe: \(CBCentralManager.authorization.rawValue)")
        if central.state != .poweredOn { cancelLearning(); stopOutputs() }
        if central.state == .poweredOn && !stopped { find() }
    }
    func find() {
        guard target == nil else { log("Verbindung läuft bereits. Für Neustart Disconnect wählen."); return }
        scanTimer?.invalidate(); central.stopScan()
        let connected = central.retrieveConnectedPeripherals(withServices: [CBUUID(string: "1812"), CBUUID(string: "180A"), CBUUID(string: "FFF0")])
        for p in connected { log("Verbundenes BLE-Gerät: \(p.name ?? "unbenannt")") }
        if let p = connected.first(where: { ($0.name ?? "").lowercased().contains("gamesir") }) { attach(p); return }
        log("Suche 30 Sekunden nach GameSir. Falls nötig Z1 aus- und wieder einschalten.")
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        scanTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: false) { [weak self] _ in
            guard let self = self, self.target == nil else { return }
            self.central.stopScan(); self.log("Kein GameSir gefunden. Verbindung/Modus prüfen und Connect / Retry wählen.")
        }
    }
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? ""
        guard name.lowercased().contains("gamesir") || name.lowercased().contains("fps-dock") else { return }
        log("Gefunden: \(name), RSSI \(RSSI), Werbung \(advertisementData)")
        if target == nil { attach(peripheral) }
    }
    func attach(_ p: CBPeripheral) {
        scanTimer?.invalidate(); central.stopScan(); target = p; p.delegate = self
        log("Verbinde mit \(p.name ?? "GameSir") …"); central.connect(p, options: nil)
    }
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        log("Verbunden. Lese verfügbare Dienste …"); peripheral.discoverServices(nil)
    }
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        log("Verbindung fehlgeschlagen: \(error?.localizedDescription ?? "unbekannt")"); target = nil
    }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        cancelLearning()
        stopOutputs()
        log("Verbindung beendet: \(error?.localizedDescription ?? "ohne Fehler")"); target = nil
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let e = error { log("Dienste: \(e.localizedDescription)"); return }
        for service in peripheral.services ?? [] {
            log("SERVICE \(service.uuid)"); peripheral.discoverCharacteristics(nil, for: service)
        }
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let e = error { log("Characteristics: \(e.localizedDescription)"); return }
        for c in service.characteristics ?? [] {
            log("CHAR \(service.uuid)/\(c.uuid) properties=0x\(String(c.properties.rawValue, radix: 16))")
            if c.properties.contains(.read) { peripheral.readValue(for: c) }
            if c.uuid == CBUUID(string: "FFE2") && c.properties.contains(.notify) { peripheral.setNotifyValue(true, for: c) }
            if service.uuid == CBUUID(string: "1812") { peripheral.discoverDescriptors(for: c) }
        }
        log("Dienste von \(service.uuid) erfasst. Jetzt Tasten einzeln drücken und loslassen.")
    }
    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        log("NOTIFY \(characteristic.uuid): \(characteristic.isNotifying) \(error?.localizedDescription ?? "")")
        if characteristic.uuid == CBUUID(string: "FFE2") && (!characteristic.isNotifying || error != nil) { cancelLearning(); stopOutputs() }
    }
    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        cancelLearning(); stopOutputs(); log("Bluetooth-Dienste geändert. Ausgabe gestoppt; Dienste werden neu gelesen.")
        peripheral.discoverServices(nil)
    }
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let hex = (characteristic.value ?? Data()).map { String(format: "%02x", $0) }.joined(separator: " ")
        log("DATA \(characteristic.service?.uuid.uuidString ?? "?")/\(characteristic.uuid) [\(hex)] \(error?.localizedDescription ?? "")")
        guard characteristic.uuid == CBUUID(string: "FFE2"), keyboard.enabled || mouse.enabled || learningSlot != nil else { return }
        if let data = characteristic.value {
            let b = Array(data)
            if b.count == 6, b[0] == 0xa5, b[1] == 6, b[2] == 2,
               b.dropLast().reduce(UInt8(0), { $0 &+ $1 }) == b[5] {
                cancelLearning(); stopOutputs(); log("Z1-Gerätestatus geändert: Ausgabe gestoppt. Bei Bedarf erneut aktivieren."); return
            }
        }
        guard error == nil, let data = characteristic.value, let report = KeyReport.decode(data),
              let mouseReport = MouseReport.decode(data) else {
            cancelLearning(); stopOutputs(); log("Ungültiger Eingabereport: Ausgabe vorsorglich gestoppt."); return
        }
        if learningSlot != nil { learn(report); return }
        let extraKeys = g700Enabled ? g700Decoder.update(mouseReport.buttons) : []
        let routedMouse = g700Enabled ? G700ButtonDecoder.mouseOnly(mouseReport) : mouseReport
        if keyboard.enabled {
            if !hasBaseline {
                if report.keys.isEmpty && report.modifiers == 0 && (!g700Enabled || mouseReport.buttons & G700ButtonDecoder.mask == 0) { hasBaseline = true; log("Alle Tasten frei. Tastenausgabe aktiv.") }
            } else { keyboard.apply(report,additionalKeys:extraKeys) }
        }
        if mouse.enabled {
            if !mouseBaseline {
                if mouseReport.buttons == 0 { mouseBaseline = true; log("Alle Maustasten frei. Mausausgabe aktiv.") }
            } else { mouse.apply(routedMouse) }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverDescriptorsFor characteristic: CBCharacteristic, error: Error?) {
        if let e = error { log("Descriptor: \(e.localizedDescription)"); return }
        for d in characteristic.descriptors ?? [] where d.uuid == CBUUID(string: "2908") { peripheral.readValue(for: d) }
    }
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor descriptor: CBDescriptor, error: Error?) {
        log("DESCRIPTOR \(descriptor.characteristic?.uuid.uuidString ?? "?")/\(descriptor.uuid): \(String(describing: descriptor.value)) \(error?.localizedDescription ?? "")")
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) {
        mouse.disable(); keyboard.disable(); flushLog(); logTimer?.invalidate()
        central?.stopScan(); if let p = target { central?.cancelPeripheralConnection(p) }
    }
}

@main struct Main {
    static func main() {
        let app = NSApplication.shared
        let delegate = Probe()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}
