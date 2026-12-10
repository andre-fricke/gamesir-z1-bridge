import Cocoa
import IOKit.hid

final class Setup: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var output: NSTextView!
    var button: NSButton!
    var busy = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu(); let item = NSMenuItem(); let submenu = NSMenu()
        submenu.addItem(withTitle:"Quit G700 Receiver Setup", action:#selector(NSApplication.terminate(_:)), keyEquivalent:"q")
        item.submenu = submenu; menu.addItem(item); NSApp.mainMenu = menu
        window = NSWindow(contentRect:NSRect(x:0,y:0,width:780,height:470), styleMask:[.titled,.closable,.miniaturizable,.resizable], backing:.buffered,defer:false)
        window.title = "G700 Receiver Setup — Stored profile test"
        let label = NSTextField(wrappingLabelWithString:"Empfänger zum Einrichten vorübergehend direkt am Mac lassen. Read Profile sichert die Einstellungen. Test RAM belegt die bisherigen F1–F5-Tasten vorübergehend mit fünf unterscheidbaren Codes (einzeln drücken). Save Test Profile speichert diese Belegung dauerhaft; Restore Stored Profile stellt die Sicherung wieder her. Empfänger beim Speichern nicht abziehen. Der spätere Betrieb soll über den Empfänger am Z1 erfolgen.")
        label.frame = NSRect(x:16,y:394,width:748,height:60); label.autoresizingMask = [.width,.minYMargin]; window.contentView!.addSubview(label)
        button = NSButton(title:"Read Profile",target:self,action:#selector(readProfile)); button.frame = NSRect(x:16,y:354,width:160,height:32); button.autoresizingMask = [.minYMargin]; window.contentView!.addSubview(button)
        let test = NSButton(title:"Test RAM Codes",target:self,action:#selector(testRAM)); test.frame = NSRect(x:190,y:354,width:180,height:32);test.autoresizingMask = [.minYMargin];window.contentView!.addSubview(test)
        let restore = NSButton(title:"Restore Profile",target:self,action:#selector(restoreProfile));restore.frame = NSRect(x:384,y:354,width:180,height:32);restore.autoresizingMask = [.minYMargin];window.contentView!.addSubview(restore)
        let save = NSButton(title:"Save Test Profile",target:self,action:#selector(saveStored));save.frame = NSRect(x:16,y:310,width:220,height:32);save.autoresizingMask = [.minYMargin];window.contentView!.addSubview(save)
        let recover = NSButton(title:"Restore Stored Profile",target:self,action:#selector(restoreStored));recover.frame = NSRect(x:250,y:310,width:240,height:32);recover.autoresizingMask = [.minYMargin];window.contentView!.addSubview(recover)
        let scroll = NSScrollView(frame:NSRect(x:16,y:16,width:748,height:276));scroll.hasVerticalScroller = true;scroll.autoresizingMask = [.width,.height]
        output = NSTextView(frame:scroll.bounds);output.isEditable = false;output.font = .monospacedSystemFont(ofSize:12,weight:.regular);output.autoresizingMask = [.width];output.isVerticallyResizable = true;output.textContainer?.widthTracksTextView = true
        scroll.documentView = output;window.contentView!.addSubview(scroll)
        window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        append("Bereit. Read Profile startet die Diagnose. Falls macOS fragt: Input Monitoring für G700 Receiver Setup erlauben.")
    }
    func append(_ text:String) { output.string += text + "\n";output.scrollToEndOfDocument(nil);try? output.string.write(toFile:"/private/tmp/g700-receiver-work/setup.log",atomically:true,encoding:.utf8) }
    @objc func readProfile() { run(mode:"read") }
    @objc func testRAM() { run(mode:"ram") }
    @objc func restoreProfile() { run(mode:"restore") }
    @objc func saveStored() { run(mode:"save") }
    @objc func restoreStored() { run(mode:"restoreStored") }
    func run(mode:String) {
        guard !busy else { return }
        guard IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted else {
            append("Freigabe erforderlich: System Settings → Privacy & Security → Input Monitoring → G700 Receiver Setup einschalten. Danach diese App beenden und erneut öffnen.")
            _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
            return
        }
        busy = true;button.isEnabled = false
        append(mode == "read" ? "Lese G700-Profil über Empfänger. Keine Einstellungsänderungen." : ((mode == "save" || mode == "restoreStored") ? "Gespeichertes Profil wird aktualisiert. Empfänger nicht abziehen, Maus eingeschaltet und wach halten." : "G700-Profildiagnose: \(mode). Gespeichertes Profil bleibt erhalten."))
        DispatchQueue.global(qos:.userInitiated).async {
            let reader = Reader(); reader.mode = mode
            reader.log = { line in DispatchQueue.main.async { self.append(line) } }
            do { try reader.run() } catch { reader.log("Fehler: \(error.localizedDescription)") }
            DispatchQueue.main.async { self.busy = false;self.button.isEnabled = true;self.append("Diagnose beendet.") }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
}
@main struct Main {
    static func main() {
        let app = NSApplication.shared;let delegate = Setup();app.delegate = delegate;app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}
