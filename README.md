# GameSir Z1 Bluetooth Bridge

Lokaler macOS-Prototyp für den GameSir Z1. Der zusätzliche BLE-Kanal FFE2 liefert Tastaturzustände, obwohl das sichtbare HID-Profil nur Multimedia-Tasten beschreibt. Die Bridge übersetzt diese Zustände mit CGEvent in macOS-Tastendrücke.

## Start

`zsh build.sh` erstellt **GameSir Z1 Bridge.app** im gleichen Ordner.

1. Z1 per Bluetooth verbunden lassen und App öffnen.
2. **Connect / Retry** wählen. Falls macOS fragt, **Bluetooth** erlauben.
3. **Enable Keyboard** wählen. Die erforderliche Freigabe befindet sich in **System Settings → Privacy & Security → Device Control and Data Access** (auf älteren macOS-Versionen **Accessibility**). Dort die App erlauben, danach erneut **Enable Keyboard** wählen.
4. Eine Z1-Taste kurz drücken und loslassen. Die App wartet zuerst auf einen vollständig losgelassenen Zustand und zeigt dann „Tastenausgabe aktiv“.
5. In **TextEdit** A, W, 1, Space, Shift+A und W+A testen.

**Disable Keyboard**, **Disconnect** oder Beenden stoppt die Ausgabe und lässt gehaltene Tasten los. Bluetooth-Ausfall, Schlafmodus, Sitzungswechsel, geänderte Dienste oder ungültige Pakete stoppen die Ausgabe ebenfalls. Nach erneuter Verbindung muss die Ausgabe wieder manuell aktiviert werden. Die Ausgabe geht an die aktuelle Vordergrund-App.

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
- Die Tastenausgabe wurde nach erneuter macOS-Freigabe vom Benutzer als funktionierend bestätigt. Spielabhängiges Verhalten muss separat geprüft werden.

Das Repository enthält den Quellcode und die gebaute **GameSir Z1 Bridge.app**. Die App wurde lokal ad hoc signiert; nach Neubauen oder Verschieben kann macOS eine erneute Freigabe erfordern. In diesem Fall die App beenden, den bisherigen Eintrag unter **Device Control and Data Access** entfernen und die aktuelle App erneut hinzufügen. Die G-Tasten-Einstellungen bleiben erhalten.

## Protokoll

Beobachtete Notifications: 18 Bytes, Header `a5 12 01`, Modifier-Maske an Offset 9, sechs HID-Keycodes an Offset 10–15, additive 8-Bit-Prüfsumme an Offset 17. Modifier-Bits 0/1/2 wurden für linke Ctrl/Shift/Alt direkt verifiziert; weitere Modifier folgen vorläufig der üblichen USB-HID-Belegung. Die übrigen Felder sind noch nicht vollständig erklärt. Initiale GATT-Reads können 20 Bytes mit Padding liefern und werden nicht als Tastaturreport verwendet, solange die Ausgabe deaktiviert ist.

Unterstützt werden die üblichen Buchstaben, Ziffern, Satzzeichen, Funktionstasten und Navigationstasten. Die aktive macOS-Tastaturbelegung bestimmt das Zeichen. Mehrere gleichzeitig gehaltene Tasten werden als Zustandsänderungen übertragen. Automatische Zeichenwiederholung ist noch nicht implementiert. Mausdaten werden nicht übersetzt. Ein harter Prozessabbruch kann keine Aufräumroutine ausführen. Ob ein bestimmtes Spiel CGEvent-Ausgabe annimmt, muss praktisch getestet werden.

Die App liest BLE-Dienste und lesbare Werte und abonniert ausschließlich FFE2. Es werden keine Hersteller-Kommandos, Firmware-Updates oder Konfigurationswerte geschrieben. Ein begrenztes lokales Diagnoseprotokoll mit empfangenen Z1-Daten liegt unter `/private/tmp/gamesir-z1-probe.log`. Nur eine Instanz gleichzeitig verwenden.

## Protokolltest

```sh
xcrun swiftc -swift-version 5 -module-cache-path /private/tmp/gamesir-z1-swift-cache -framework CoreGraphics Keyboard.swift ProtocolTests.swift -o /private/tmp/gamesir-z1-protocol-tests
/private/tmp/gamesir-z1-protocol-tests hardware-capture.log
```

Hersteller-Dokumentation zu mobilen Modi: https://gamesir.com/pages/gamesir-x1-z1-z2-fps-dock-firmware-user-guide-for-ios

Die Testaufzeichnung enthält ausschließlich die benötigten Tastaturpakete; Gerätekennungen und sonstige Diagnosewerte wurden entfernt.
