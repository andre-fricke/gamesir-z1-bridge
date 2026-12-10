# GameSir Z1 Bluetooth Bridge

Lokaler macOS-Prototyp für den GameSir Z1. Der zusätzliche BLE-Kanal FFE2 liefert Tastaturzustände, obwohl das sichtbare HID-Profil nur Multimedia-Tasten beschreibt. Die Bridge übersetzt diese Zustände mit CGEvent in macOS-Tastendrücke sowie Eingaben einer am Z1 angeschlossenen USB-Maus.

## Start

`zsh build.sh` erstellt **GameSir Z1 Bridge.app** im gleichen Ordner.

1. Z1 einschalten, den G700-Empfänger am Z1 lassen und die App öffnen. Die App startet bei Anmeldung über den eingerichteten Eintrag unter **System Settings → General → Login Items & Extensions → Open at Login**.
2. Die Bridge verbindet sich automatisch und aktiviert Tastatur und Maus, sobald FFE2-Eingaben abonniert sind. Ist der Z1 noch ausgeschaltet, werden Verbindungsversuche automatisch wiederholt.
3. Falls nötig **Bluetooth** und **System Settings → Privacy & Security → Device Control and Data Access** (auf älteren macOS-Versionen **Accessibility**) für die aktuelle App freigeben. Solange die Ausgabefreigabe fehlt, wird keine Eingabe gesendet. Nach der Freigabe die App neu starten oder die Maus kurz bewegen; die Ausgabe wird automatisch erneut geprüft.
4. Alle Tastatur- und Maustasten loslassen und die Maus kurz bewegen. Erst ein gültiger freier Report schaltet die jeweilige Ausgabe frei; seine Bewegung wird verworfen.

**Disable Keyboard** und **Disable Mouse** bleiben während dieses App-Laufs deaktiviert, auch nach Wiederverbindung oder Entsperren. **Disconnect** beendet die automatische Verbindung bis **Connect / Retry** oder zum nächsten App-Start. Beenden lässt alle gehaltenen Ausgabetasten los. Schlafmodus und gesperrte/abgemeldete Sitzung pausieren Verbindungssuche und Ausgabe; nach dem Aufwachen **und** Aktivieren der Benutzersitzung wird automatisch fortgesetzt. Ungültige Eingabepakete stoppen die Ausgabe bis **Connect / Retry** oder einer manuellen Aktivierung. G-Tasten-Konfiguration pausiert beide Ausgaben bis zum manuellen Einschalten. Die Ausgabe geht an die aktuelle Vordergrund-App.

## G700-Zusatztasten F1–F5

Die G700 wird einmalig mit dem USB-Empfänger direkt am Mac eingerichtet; danach steckt der Empfänger am USB-Port des Z1. Das Hilfsprogramm und die Wiederherstellung sind unter [G700ReceiverSetup](G700ReceiverSetup/README.md) dokumentiert. Die Originalbelegung liegt lokal in `G700ReceiverSetup/backups/` und wird nicht zu Git hochgeladen.

Die fünf bisherigen F1–F5-Tasten verwenden die Maustastenmasken `20`, `40`, `80`, `60`, `a0` (hex). Der Z1 überträgt nur die unteren acht Maustastenbits. Deshalb werden die beiden zusätzlichen Codes aus den drei freien Bits kombiniert. Zurück/Vorwärts behalten die Bits `08` und `10`; die G1–G4-Tasten am Z1 bleiben bei ihrer gespeicherten Zuordnung 7–0.

In der Bridge **G700 F1–F5 (single extra button at a time)** aktiviert lassen. Tastatur und Maus werden beim Start automatisch aktiviert; bei manueller Deaktivierung mit **Enable Keyboard** wieder einschalten. **Enable Mouse** steuert weiterhin Bewegung, Klicks und Scrollrad. Die Zusatztasten jeweils einzeln drücken und loslassen. Gleichzeitig gedrückte Zusatztasten sind nicht eindeutig unterscheidbar. Ändert sich ein nichtleerer Zusatztastencode während eines gehaltenen Tastendrucks, wird die F-Tastenausgabe bis zum vollständigen Loslassen gesperrt.

Die Bridge führt F-Tasten vom Z1 und der Maus zusammen; das Loslassen einer Quelle lässt eine auf der anderen Quelle gehaltene F-Taste nicht los. Beim Ausschalten der Ausgabe, Trennen oder Beenden werden alle ausgegebenen Tasten freigegeben. Ohne G700-Modus werden die zusätzlichen Maustasten normal weitergereicht.

## USB-Maus am Z1

1. Maus bzw. ihren USB-Empfänger am USB-Host-Port des Z1 anschließen und den Z1 per Bluetooth verbinden.
2. Die automatische Verbindung und Mausaktivierung abwarten. Bei manueller Deaktivierung **Connect / Retry** bzw. **Enable Mouse** wählen. Es wird dieselbe macOS-Freigabe wie für die Tastaturausgabe benötigt.
3. Alle Maustasten loslassen und die Maus bewegen. Der erste Report ohne gehaltene Maustasten aktiviert die Ausgabe; seine Bewegung wird verworfen.
4. Bewegung, Linksklick, Rechtsklick, Mittelklick, Doppelklick, Ziehen und vertikales Scrollen praktisch testen.

**Disable Mouse** lässt gehaltene Maustasten los und stoppt nur die Maus. **Disconnect**, Beenden, Schlafmodus, Sitzungswechsel, ungültige Pakete oder geänderte Dienste stoppen beide Ausgaben. Das Anlernen/Zurücksetzen der G-Tasten stoppt ebenfalls beide Ausgaben. Ein kurzer Z1-Statusreport (z. B. beim Umstecken des Empfängers) gibt gehaltene Tasten frei und pausiert die Ausgabe. Nach dem nächsten gültigen freien Report werden die gewünschten Ausgaben automatisch wieder aktiviert.

Die Logitech G700 wurde für die Protokollanalyse verwendet. Nachgewiesen sind relative X/Y-Bewegung, drei Standardtasten und das vertikale Scrollrad. Der Zustandsautomat berücksichtigt bis zu acht übertragene Maustastenbits; zusätzliche G700-Tasten sind damit nur nutzbar, soweit der Z1 sie tatsächlich als Maustasten oder Tastaturcodes weitergibt. Die separaten Tastaturberichte der G700 werden vom Z1 verworfen; für F1–F5 wird deshalb das oben beschriebene gespeicherte Mausprofil verwendet. Maus-Herstellerprofile und Logitech-Konfigurationsprotokolle werden nicht durchgereicht. Horizontales Scrollen und eine einstellbare Mausbeschleunigung sind nicht implementiert. Die Bewegung wird direkt in macOS-Koordinaten übersetzt; Hardware-DPI beeinflusst die Geschwindigkeit.

Tastatur und Maus lassen sich unabhängig aktivieren. Shift/Ctrl/Alt der Bridge werden an Mausereignisse übergeben. Im Alltag reicht die Bridge an die Vordergrund-App weiter; sie muss nicht im Vordergrund bleiben.

## G1–G4 als 7, 8, 9 und 0

Die vier **Learn G1 → 7** bis **Learn G4 → 0**-Buttons lernen die tatsächlich vom Z1 gesendeten Codes. Hierfür muss der Z1 verbunden sein. Die Tastenausgabe wird während des Lernens ausgeschaltet.

1. **Learn G1 → 7** anklicken.
2. Nur G1 zweimal kurz drücken und jeweils loslassen. Das erste Loslassen bestätigt, dass keine Taste mehr gehalten wird; der zweite Tastendruck wird gespeichert.
3. Für G2 → 8, G3 → 9 und G4 → 0 wiederholen. Jede Lernphase endet nach 25 Sekunden ohne Eingabe; bei Bedarf erneut anklicken.
4. Die Buttons zeigen nach erfolgreichem Lernen den gespeicherten Code. Mit **Enable Keyboard** die Ausgabe wieder aktivieren, danach eine Taste drücken und loslassen.

Die Belegung bleibt bei einem Neustart in den lokalen App-Einstellungen erhalten. **Reset G Keys** löscht nur diese vier Zuordnungen. Eine Quelle kann nicht gleichzeitig zwei G-Tasten zugeordnet sein. Beim Lernen nur die gewünschte G-Taste ohne Shift/Ctrl/Alt drücken. Bei Fehler oder Zeitablauf bleibt die bisherige Belegung erhalten.

Die Übersetzung gilt in der Mac-Bridge. Wenn eine andere physische Taste denselben Bluetooth-Code sendet, gilt dieselbe Übersetzung auch für diese Taste; identische Codes lassen sich softwareseitig nicht unterscheiden. Gleichzeitige Eingaben, die dieselbe Ausgabetaste ergeben, werden zusammengefasst und erst nach Loslassen beider Quellen freigegeben.

## Verifizierter Stand

- Build und lokale Codesignatur erfolgreich.
- Echte BLE-Verbindung und Notification-Abonnement auf FFE2 am vorhandenen Z1 erfolgreich.
- 18 echte Hardwarepakete: A, W, 1, Space, linke Shift/Ctrl/Alt, W+A und Loslassen dekodiert.
- Protokolltest mit Hardwareaufzeichnung: gültige Pakete angenommen, falsche Prüfsummen, abgeschnittene Pakete und HID-Rollover verworfen.
- G-Tasten-Übersetzung getestet: vier Zuordnungen, Mehrfachtasten, gleiche Ausgabetaste aus zwei Quellen, Ablehnung doppelter/ungültiger Quellen und erneutes Anlernen. Die tatsächliche Belegung wird mit dem beschriebenen Lernvorgang pro Benutzer gespeichert.
- 733 echte G700-Mauspakete dekodiert. Tests prüfen Achsenrichtungen und Vorzeichen, Maustasten, Scrollrad, wiederholte relative Bewegung, Ziehen, mehrere Tasten, Freigabe beim Stoppen und parallele Tastaturdaten. Bewegung, Klicks und Scrollrad wurden vom Benutzer in macOS bestätigt.
- Die Tastenausgabe wurde nach erneuter macOS-Freigabe vom Benutzer als funktionierend bestätigt. Spielabhängiges Verhalten muss separat geprüft werden.

Das Repository enthält den Quellcode und die gebaute **GameSir Z1 Bridge.app**. Die App wurde lokal ad hoc signiert; nach Neubauen oder Verschieben kann macOS eine erneute Freigabe erfordern. In diesem Fall die App beenden, den bisherigen Eintrag unter **Device Control and Data Access** entfernen und die aktuelle App erneut hinzufügen. Die G-Tasten-Einstellungen bleiben erhalten.

## Protokoll

Beobachtete Notifications: 18 Bytes, Header `a5 12 01`, Modifier-Maske an Offset 9, sechs HID-Keycodes an Offset 10–15, additive 8-Bit-Prüfsumme an Offset 17. Modifier-Bits 0/1/2 wurden für linke Ctrl/Shift/Alt direkt verifiziert; weitere Modifier folgen vorläufig der üblichen USB-HID-Belegung. Mausfelder: Tastenbitmaske an Offset 3, vorzeichenbehaftete 16-Bit-X/Y-Deltas in Big Endian an Offset 4–5 und 6–7, vorzeichenbehaftetes 8-Bit-Scrollrad an Offset 8. Offset 16 ist noch nicht erklärt. Kurze Statusreports haben sechs Bytes mit Header `a5 06 02` und derselben additiven Prüfsumme. Initiale GATT-Reads können 20 Bytes mit Padding liefern; die Bridge liest FFE2 deshalb nicht aktiv, sondern verwendet ausschließlich seine Notifications.

Unterstützt werden die üblichen Buchstaben, Ziffern, Satzzeichen, Funktionstasten und Navigationstasten. Die aktive macOS-Tastaturbelegung bestimmt das Zeichen. Mehrere gleichzeitig gehaltene Tasten werden als Zustandsänderungen übertragen. Automatische Zeichenwiederholung ist noch nicht implementiert. Ein harter Prozessabbruch kann keine Aufräumroutine ausführen. Ob ein bestimmtes Spiel CGEvent-Ausgabe annimmt, muss praktisch getestet werden.

Die App liest BLE-Dienste und lesbare Werte und abonniert ausschließlich FFE2. Es werden keine Hersteller-Kommandos, Firmware-Updates oder Konfigurationswerte geschrieben. Ein begrenztes lokales Diagnoseprotokoll mit empfangenen Z1-Daten liegt unter `/private/tmp/gamesir-z1-probe.log`. Nur eine Instanz gleichzeitig verwenden.

## Protokolltests

```sh
xcrun swiftc -swift-version 5 -module-cache-path /private/tmp/gamesir-z1-swift-cache -framework CoreGraphics Keyboard.swift ProtocolTests.swift -o /private/tmp/gamesir-z1-protocol-tests
/private/tmp/gamesir-z1-protocol-tests hardware-capture.log
xcrun swiftc -swift-version 5 -module-cache-path /private/tmp/gamesir-z1-swift-cache -framework Cocoa Keyboard.swift Mouse.swift MouseProtocolTests.swift -o /private/tmp/gamesir-z1-mouse-tests
/private/tmp/gamesir-z1-mouse-tests mouse-capture.log
```

Hersteller-Dokumentation zu mobilen Modi: https://gamesir.com/pages/gamesir-x1-z1-z2-fps-dock-firmware-user-guide-for-ios

Zusätzlicher Offline-Test für die G700-Decodierung (ohne Eingabeausgabe):

```sh
xcrun swiftc -module-cache-path /private/tmp/gamesir-z1-swift-cache -framework Cocoa Keyboard.swift Mouse.swift G700.swift G700Tests.swift -o /private/tmp/gamesir-z1-g700-tests
/private/tmp/gamesir-z1-g700-tests
```

Am 10.12.2026 praktisch bestätigt: alle fünf Codes über den G700-Empfänger am Z1 empfangen und in Karabiner-EventViewer als macOS-Tasten 122, 120, 99, 118 und 96 (F1–F5) mit jeweils Down/Up beobachtet. Zurück/Vorwärts behalten die separaten Maustasten 4/5. Der G700-Test verwendet zusätzlich die bereinigten echten Pakete aus `g700-capture.log`.

Die Testaufzeichnungen enthalten ausschließlich die benötigten Tastatur- bzw. Mauspakete; Gerätekennungen und sonstige Diagnosewerte wurden entfernt.

## Automatischer Start: Offline-Zustandsprüfung

```sh
xcrun swiftc -module-cache-path /private/tmp/gamesir-z1-swift-cache AutoStart.swift AutoStartTests.swift -o /private/tmp/gamesir-z1-autostart-tests
/private/tmp/gamesir-z1-autostart-tests
```

Geprüft werden Startabsicht, manuelles Stoppen, getrennte Schlaf-/Sitzungssperre, Fehlerpause und Konfigurationspause. Es werden keine Eingaben erzeugt.
