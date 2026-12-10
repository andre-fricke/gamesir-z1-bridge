import Foundation

struct AutoStartState {
    var connectionRequested = true
    var sessionActive = true
    var awake = true
    var keyboardRequested = true
    var mouseRequested = true
    var inputFault = false
    var shouldConnect: Bool { connectionRequested && sessionActive && awake }
    var mayEnableOutputs: Bool { shouldConnect && !inputFault }
    mutating func connect() { connectionRequested = true;inputFault = false }
    mutating func pauseForConfiguration() { keyboardRequested = false;mouseRequested = false }
}
