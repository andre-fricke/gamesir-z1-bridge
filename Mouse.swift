import Cocoa

struct MouseReport: Equatable {
    let buttons: UInt8
    let dx: Int16
    let dy: Int16
    let wheel: Int8

    static func decode(_ data: Data) -> Self? {
        guard KeyReport.decode(data) != nil else { return nil }
        let b = Array(data)
        return Self(buttons: b[3], dx: Int16(bitPattern: UInt16(b[4]) << 8 | UInt16(b[5])),
                    dy: Int16(bitPattern: UInt16(b[6]) << 8 | UInt16(b[7])), wheel: Int8(bitPattern: b[8]))
    }
}

enum MouseAction: Equatable {
    case button(Int, Bool)
    case move(Int16, Int16, UInt8)
    case scroll(Int8)
}

struct MouseState {
    private(set) var buttons: UInt8 = 0
    mutating func update(_ report: MouseReport) -> [MouseAction] {
        var actions: [MouseAction] = []
        for i in 0..<8 where (buttons ^ report.buttons) & (1 << i) != 0 {
            actions.append(.button(i, report.buttons & (1 << i) != 0))
        }
        buttons = report.buttons
        if report.dx != 0 || report.dy != 0 { actions.append(.move(report.dx, report.dy, buttons)) }
        if report.wheel != 0 { actions.append(.scroll(report.wheel)) }
        return actions
    }
    mutating func release() -> [MouseAction] {
        update(MouseReport(buttons: 0, dx: 0, dy: 0, wheel: 0))
    }
}

final class MouseOutput {
    private var state = MouseState()
    private let source = CGEventSource(stateID: .privateState)
    private(set) var enabled = false
    var keyboardFlags: (() -> CGEventFlags)?
    private var clickHistory: [Int: (time: TimeInterval, point: CGPoint, count: Int)] = [:]

    func enable() -> Bool {
        guard CGPreflightPostEventAccess() else { return false }
        enabled = true; return true
    }
    func disable() {
        for action in state.release() { emit(action) }
        enabled = false; clickHistory.removeAll()
    }
    func apply(_ report: MouseReport) {
        guard enabled else { return }
        for action in state.update(report) { emit(action) }
    }
    private func post(_ event: CGEvent?) {
        guard let event = event else { return }
        event.flags = CGEventSource.flagsState(.combinedSessionState).union(keyboardFlags?() ?? [])
        event.setIntegerValueField(.eventSourceUserData, value: 0x47535a31)
        event.post(tap: .cghidEventTap)
    }
    private func buttonEvent(_ button: Int, down: Bool, at point: CGPoint) {
        let mouseButton: CGMouseButton = button == 0 ? .left : button == 1 ? .right : .center
        let type: CGEventType = button == 0 ? (down ? .leftMouseDown : .leftMouseUp)
            : button == 1 ? (down ? .rightMouseDown : .rightMouseUp)
            : (down ? .otherMouseDown : .otherMouseUp)
        let now = ProcessInfo.processInfo.systemUptime
        if down {
            let old = clickHistory[button]
            let near = old.map { hypot($0.point.x - point.x, $0.point.y - point.y) <= 4 } ?? false
            let repeated = old.map { now - $0.time <= NSEvent.doubleClickInterval } ?? false
            clickHistory[button] = (now, point, near && repeated ? (old!.count + 1) : 1)
        }
        let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: mouseButton)
        event?.setIntegerValueField(.mouseEventButtonNumber, value: Int64(button))
        event?.setIntegerValueField(.mouseEventClickState, value: Int64(clickHistory[button]?.count ?? 1))
        post(event)
    }
    private func emit(_ action: MouseAction) {
        let current = CGEvent(source: nil)?.location ?? .zero
        switch action {
        case .button(let button, let down): buttonEvent(button, down: down, at: current)
        case .move(let dx, let dy, let buttons):
            let point = clipped(CGPoint(x: current.x + CGFloat(dx), y: current.y + CGFloat(dy)))
            let type: CGEventType = buttons & 1 != 0 ? .leftMouseDragged
                : buttons & 2 != 0 ? .rightMouseDragged : buttons != 0 ? .otherMouseDragged : .mouseMoved
            let first = (0..<8).first { buttons & (1 << $0) != 0 } ?? 0
            let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point,
                                mouseButton: first == 0 ? .left : first == 1 ? .right : .center)
            event?.setIntegerValueField(.mouseEventButtonNumber, value: Int64(first))
            event?.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx))
            event?.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy))
            post(event)
        case .scroll(let wheel):
            post(CGEvent(scrollWheelEvent2Source: source, units: .line, wheelCount: 1,
                         wheel1: Int32(wheel), wheel2: 0, wheel3: 0))
        }
    }
    private func clipped(_ point: CGPoint) -> CGPoint {
        var displays = [CGDirectDisplayID](repeating: 0, count: 32)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(displays.count), &displays, &count) == .success else { return point }
        let bounds = displays.prefix(Int(count)).map { CGDisplayBounds($0) }.filter { !$0.isEmpty }
        if bounds.contains(where: { $0.contains(point) }) { return point }
        return bounds.map { rect in
            CGPoint(x: min(max(point.x, rect.minX), rect.maxX - 1), y: min(max(point.y, rect.minY), rect.maxY - 1))
        }.min(by: { hypot($0.x - point.x, $0.y - point.y) < hypot($1.x - point.x, $1.y - point.y) }) ?? point
    }
}
