import Foundation
@main struct ProfileTests {
 static func main() throws {
  let path = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "G700ReceiverSetup/backups/page-2.bin"
  let original = Array(try Data(contentsOf:URL(fileURLWithPath:path)))
  let reader = Reader()
  let mapped = try reader.mappedProfile(original)
  precondition(mapped.count == 512)
  let expected: [[UInt8]] = [[0x81,0x20,0],[0x81,0x40,0],[0x81,0x80,0],[0x81,0x60,0],[0x81,0xa0,0]]
  for i in 0..<5 { precondition(Array(mapped[50+i*3..<53+i*3]) == expected[i]) }
  let allowed = Set(Array(50..<65)+[510,511])
  for i in 0..<512 where !allowed.contains(i) { precondition(original[i] == mapped[i]) }
  precondition(Array(mapped[44..<50]) == [0x81,8,0,0x81,16,0])
  precondition(reader.checksum(Array(mapped.prefix(510))) == UInt16(mapped[510]) << 8 | UInt16(mapped[511]))
  var corrupt = original;corrupt[0] ^= 1
  do { _ = try reader.mappedProfile(corrupt);fatalError("Corrupt profile accepted") } catch {}
  do { _ = try reader.mappedProfile([1,2,3]);fatalError("Truncated profile accepted") } catch {}
  print("PASS: five unique single-button codes, Back/Forward preserved, all unrelated 495 profile bytes unchanged, valid CRC; corrupt/truncated originals rejected. No hardware writes.")
 }
}
