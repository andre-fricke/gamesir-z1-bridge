import Foundation
@main struct G700Tests {
 static func main() {
  var decoder = G700ButtonDecoder()
  for (code,usage) in G700ButtonDecoder.usages {
   precondition(decoder.update(code) == [usage])
   precondition(decoder.update(code | 0x18) == [usage]) // Back/Forward may coexist.
   precondition(decoder.update(0) == [])
  }
  precondition(decoder.update(0x20) == [58])
  precondition(decoder.update(0x60) == []) // A second extra key cannot create F4 mid-press.
  precondition(decoder.update(0x40) == [])
  precondition(decoder.update(0) == [])
  precondition(decoder.update(0xc0) == [])
  precondition(decoder.update(0x80) == [])
  decoder.reset()
  precondition(decoder.update(0xa0) == [62])
  let original = MouseReport(buttons:0xff,dx:3,dy:-4,wheel:1)
  precondition(G700ButtonDecoder.mouseOnly(original) == MouseReport(buttons:0x1f,dx:3,dy:-4,wheel:1))
  var bindings = GKeyBindings();precondition(bindings.learn(slot:0,usage:58))
  precondition(KeySourceUnion.combine(keyboard:[58],additional:[58],bindings:bindings) == [36,58])
  let held = KeySourceUnion.combine(keyboard:[59],additional:[59],bindings:GKeyBindings())
  let afterMouseRelease = KeySourceUnion.combine(keyboard:[59],additional:[],bindings:GKeyBindings())
  precondition(held == afterMouseRelease) // Releasing either source must not release the other.
  let fixture = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "g700-capture.log"
  let lines = try! String(contentsOfFile:fixture,encoding:.utf8).split(separator:"\n")
  var real = G700ButtonDecoder();var prior: Set<UInt8> = [];var presses: [UInt8] = [];var releases: [UInt8] = []
  var mouse = MouseState();var clicks: [MouseAction] = []
  for line in lines {
   let data = Data(line.split(separator:" ").map { UInt8($0,radix:16)! })
   let report = MouseReport.decode(data)!
   let next = real.update(report.buttons)
   presses += next.subtracting(prior).sorted();releases += prior.subtracting(next).sorted();prior = next
   clicks += mouse.update(G700ButtonDecoder.mouseOnly(report))
  }
  precondition(presses == [58,59,60,61,62] && releases == presses && prior.isEmpty)
  let buttonEvents = clicks.filter { if case .button = $0 { return true };return false }
  precondition(buttonEvents == [.button(3,true),.button(3,false),.button(4,true),.button(4,false)])
  print("PASS: real Z1 F1–F5 press/release sequence; Back/Forward remain independent mouse clicks.")
  print("PASS: five codes, repeated packets, Back/Forward coexistence, overlap lockout/reset, mouse stripping, independent F-key source union. No input events emitted.")
 }
}
