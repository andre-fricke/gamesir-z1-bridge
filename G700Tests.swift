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
  print("PASS: five codes, repeated packets, Back/Forward coexistence, overlap lockout/reset, mouse stripping, independent F-key source union. No input events emitted.")
 }
}
