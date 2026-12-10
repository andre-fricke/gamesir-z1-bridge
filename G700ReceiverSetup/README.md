# G700 receiver profile setup (experimental)

This local macOS helper configures the Logitech G700 through its c531 USB receiver. Connect the receiver directly to the Mac during setup. Normal operation is intended to use the receiver plugged into the GameSir Z1.

The original profile is backed up under `G700ReceiverSetup/backups/`. This private directory is excluded from Git. Keep a separate copy before changing the profile; a fresh repository clone does not contain your original settings. The helper is currently specific to this Mac/repository path and the verified profile directory (one enabled profile on page 2).

Allow the exact app in System Settings → Privacy & Security → Input Monitoring. After rebuilding an ad-hoc-signed app, remove its old entry and add the current app again, then restart it. For receiver profile access, temporarily turn off Modify events for the **keyboard** USB Receiver interface in Karabiner-Elements → Devices. Restore that setting afterwards. Keep the mouse awake during profile access.

- Read Profile reads pages 1–6 without overwriting existing original backups.
- Test RAM temporarily maps the five original F1–F5 assignments to five single-button codes. The G700 acknowledges activation but still reports profile index 0. Verify actual input; that index is not evidence that the mapping failed. Unplugging the receiver resets this temporary mapping.
- Restore Profile selects stored profile 1; it does not rewrite flash.
- Save Test Profile persists that mapping in profile page 2, using two verified 256-byte RAM transfers and a final 512-byte readback with CRC. Mouse buttons 1–5, including Back/Forward, remain unchanged. Other profile bytes are preserved except the five bindings and CRC.
- Restore Stored Profile rewrites the original backed-up page 2 and verifies it. A failed save attempts original-profile recovery automatically; check the displayed recovery result before unplugging.

## Current hardware findings

The G700 receiver emits mouse buttons 6–10 directly on the Mac. The Z1 forwards buttons 6, 7 and 8 but discards 9 and 10; byte 16 stays zero. The final profile therefore uses masks 0x20, 0x40, 0x80, 0x60 and 0xa0 for F1–F5. Back/Forward keep masks 0x08/0x10. The bridge decodes the five codes when G700 mode and keyboard output are enabled. Extra mouse buttons must be pressed one at a time; simultaneous extra presses are inherently ambiguous. A nonzero code change locks decoding until all extra buttons are released. On 2026-12-10 the final codes were verified over Z1 Bluetooth. macOS EventViewer received down/up for keycodes 122, 120, 99, 118 and 96 (F1–F5). Back/Forward remained independent mouse buttons 4/5.

## Build and offline profile checks

From the repository root:

```sh
zsh G700ReceiverSetup/build.sh
xcrun swiftc -module-cache-path /private/tmp/g700-receiver-build-cache -framework IOKit G700ReceiverSetup/ReadProfile.swift G700ReceiverSetup/ProfileTests.swift -o /private/tmp/g700-profile-tests
/private/tmp/g700-profile-tests G700ReceiverSetup/backups/page-2.bin
```

The offline check emits no hardware commands. It checks all five button codes, unchanged Back/Forward and other profile bytes, CRC, and rejection of corrupt/truncated originals.

Protocol reference: [libratbag HID++ 1.0 driver](https://github.com/libratbag/libratbag/blob/master/src/hidpp10.c). Logs remain local at `/private/tmp/g700-receiver-work/setup.log`.
