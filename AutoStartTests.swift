import Foundation
@main struct AutoStartTests {
 static func main() {
  var state = AutoStartState()
  precondition(state.shouldConnect && state.mayEnableOutputs && state.keyboardRequested && state.mouseRequested)
  state.keyboardRequested = false
  state.sessionActive = false
  precondition(!state.shouldConnect && !state.mayEnableOutputs)
  state.sessionActive = true
  precondition(state.shouldConnect && state.mayEnableOutputs && !state.keyboardRequested && state.mouseRequested)
  state.awake = false;state.sessionActive = false
  state.awake = true
  precondition(!state.shouldConnect && !state.mayEnableOutputs) // Wake does not unlock the user session.
  state.sessionActive = true;state.awake = false
  precondition(!state.shouldConnect && !state.mayEnableOutputs)
  state.awake = true
  state.connectionRequested = false
  precondition(!state.shouldConnect && !state.mayEnableOutputs)
  state.connect()
  precondition(state.shouldConnect && !state.keyboardRequested && state.mouseRequested)
  state.inputFault = true
  precondition(!state.mayEnableOutputs)
  state.connect()
  precondition(state.mayEnableOutputs)
  state.pauseForConfiguration()
  precondition(!state.keyboardRequested && !state.mouseRequested)
  state.sessionActive = false;state.sessionActive = true;state.connect()
  precondition(!state.keyboardRequested && !state.mouseRequested)
  print("PASS: automatic startup, delayed connection eligibility, manual Disconnect/Disable preserved, sleep/session pause, input fault recovery, configuration pause. No input events emitted.")
 }
}
