// MouseSwipe — emulates the three-finger trackpad swipe while a mouse button is held.
//
// Hold the chosen button (MOUSE_5 by default) and move the mouse. The program posts the
// same gesture events the trackpad generates (DockSwipe), so:
//   • left / right → Spaces slide smoothly, following the mouse,
//   • up           → Mission Control (smooth, like three fingers up),
//   • down         → App Exposé (like three fingers down).
// On release, the system decides — just like with the trackpad — whether to complete
// the transition (enough distance or speed) or snap back.
// A plain click without movement is passed through (e.g. "forward" in a browser).
//
// The event format is undocumented (private API); based on the Mac Mouse Fix project.

import ApplicationServices
import Cocoa

// MARK: - Configuration

struct Config {
    var button: Int64 = 4          // CGEvent button number: 2 = middle, 3 = MOUSE_4, 4 = MOUSE_5
    var distance: Double = 500     // mouse movement (px) equal to one full Space
    var deadzone: Double = 6       // movement (px) before the gesture starts (and locks its axis)
    var invertH = false
    var invertV = false
    var vertical = true
    var passthrough = true
    var verbose = false
    var selftest = false

    static func parse(_ args: [String]) -> Config {
        var c = Config()
        var i = 1
        func next() -> String {
            i += 1
            guard i < args.count else { fail("Missing value for \(args[i - 1])") }
            return args[i]
        }
        while i < args.count {
            switch args[i] {
            case "--button", "-b":
                guard let n = Int64(next()), n >= 3 else { fail("--button: expected a number >= 3 (3 = middle, 4, 5, ...)") }
                c.button = n - 1
            case "--distance", "-d":
                guard let d = Double(next()), d > 0 else { fail("--distance: expected a number > 0") }
                c.distance = d
            case "--deadzone":
                guard let d = Double(next()), d >= 0 else { fail("--deadzone: expected a number >= 0") }
                c.deadzone = d
            case "--invert": c.invertH = true
            case "--invert-vertical": c.invertV = true
            case "--no-vertical": c.vertical = false
            case "--no-passthrough": c.passthrough = false
            case "--verbose", "-v": c.verbose = true
            case "--selftest": c.selftest = true
            case "--help", "-h":
                print("""
                Usage: MouseSwipe [options]
                  -b, --button N        trigger button (default 5 = MOUSE_5; 4 = MOUSE_4, 3 = middle)
                  -d, --distance PX     mouse movement equal to one Space (default 500; lower = more sensitive)
                      --deadzone PX     movement before the gesture starts (default 6)
                      --invert          invert horizontal direction
                      --invert-vertical invert vertical direction
                      --no-vertical     disable up/down gestures
                      --no-passthrough  don't pass through a plain click of the button
                  -v, --verbose         log events
                      --selftest        swipe one Space over and back, then report the result
                """)
                exit(0)
            default:
                fail("Unknown option: \(args[i]) (see --help)")
            }
            i += 1
        }
        return c
    }
}

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write((msg + "\n").data(using: .utf8)!)
    exit(1)
}

// Line-buffered stdout so messages show up in the launchd log file immediately.
setvbuf(stdout, nil, _IOLBF, 0)

let config = Config.parse(CommandLine.arguments)

func log(_ s: @autoclosure () -> String) {
    if config.verbose { print(s()) }
}

let kSyntheticMarker: Int64 = 0x4D53_5750 // "MSWP" — tags events we post ourselves

// MARK: - DockSwipe gesture simulation (private CGEvent fields)

enum SwipeAxis: Double {
    case horizontal = 1   // switch Spaces
    case vertical = 2     // Mission Control / App Exposé
}

enum Phase: Double {      // IOHIDEventPhaseBits
    case began = 1, changed = 2, ended = 4, cancelled = 8
}

private enum Field {
    static let type: CGEventField = CGEventField(rawValue: 55)!
    static let gestureHIDType: CGEventField = CGEventField(rawValue: 110)!
    static let field41: CGEventField = CGEventField(rawValue: 41)!
    static let motion: CGEventField = CGEventField(rawValue: 123)!
    static let offset: CGEventField = CGEventField(rawValue: 124)!
    static let exitSpeed1: CGEventField = CGEventField(rawValue: 129)!
    static let exitSpeed2: CGEventField = CGEventField(rawValue: 130)!
    static let phase1: CGEventField = CGEventField(rawValue: 132)!
    static let phase2: CGEventField = CGEventField(rawValue: 134)!
    static let offsetFloatBits: CGEventField = CGEventField(rawValue: 135)!
    static let invertedFromDevice: CGEventField = CGEventField(rawValue: 136)!
    static let motion2: CGEventField = CGEventField(rawValue: 165)!
}

private let kCGSEventGesture: Double = 29
private let kCGSEventDockControl: Double = 30
private let kIOHIDEventTypeDockSwipe: Double = 23
private let kField41Value: Double = 33231

final class DockSwipe {
    private(set) var offset: Double = 0   // accumulated offset; 1.0 ≈ one Space
    private var lastDelta: Double = 0
    private var axis: SwipeAxis = .horizontal

    func begin(_ axis: SwipeAxis, delta: Double) {
        self.axis = axis
        offset = delta
        lastDelta = delta
        send(.began)
    }

    func change(_ delta: Double) {
        guard delta != 0 else { return }
        offset += delta
        lastDelta = delta
        send(.changed)
    }

    func end(cancel: Bool = false) {
        let phase: Phase = cancel ? .cancelled : .ended
        send(phase)
        // The Dock occasionally gets stuck mid-gesture; a second end event fixes that.
        let (a, o, l) = (axis, offset, lastDelta)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            DockSwipe.post(phase, axis: a, offset: o, lastDelta: l)
        }
    }

    private func send(_ phase: Phase) {
        DockSwipe.post(phase, axis: axis, offset: offset, lastDelta: lastDelta)
    }

    private static func post(_ phase: Phase, axis: SwipeAxis, offset: Double, lastDelta: Double) {
        guard let e30 = CGEvent(source: nil), let e29 = CGEvent(source: nil) else { return }

        e29.setDoubleValueField(Field.type, value: kCGSEventGesture)
        e29.setDoubleValueField(Field.field41, value: kField41Value)

        e30.setDoubleValueField(Field.type, value: kCGSEventDockControl)
        e30.setDoubleValueField(Field.gestureHIDType, value: kIOHIDEventTypeDockSwipe)
        e30.setDoubleValueField(Field.phase1, value: phase.rawValue)
        e30.setDoubleValueField(Field.phase2, value: phase.rawValue)
        e30.setDoubleValueField(Field.offset, value: offset)
        let bits = Float32(offset).bitPattern
        e30.setIntegerValueField(Field.offsetFloatBits, value: Int64(bits))
        e30.setDoubleValueField(Field.field41, value: kField41Value)
        e30.setDoubleValueField(Field.motion, value: axis.rawValue)
        e30.setDoubleValueField(Field.motion2, value: axis.rawValue)
        e30.setDoubleValueField(Field.invertedFromDevice, value: 0)

        if phase == .ended || phase == .cancelled {
            let exitSpeed = lastDelta * 100
            e30.setDoubleValueField(Field.exitSpeed1, value: exitSpeed)
            e30.setDoubleValueField(Field.exitSpeed2, value: exitSpeed)
        }

        e30.setIntegerValueField(.eventSourceUserData, value: kSyntheticMarker)
        e29.setIntegerValueField(.eventSourceUserData, value: kSyntheticMarker)
        e30.post(tap: .cgSessionEventTap)
        e29.post(tap: .cgSessionEventTap)
        log(String(format: "DockSwipe %@ axis=%.0f offset=%.3f", "\(phase)", axis.rawValue, offset))
    }
}

// MARK: - Mouse gesture state

final class GestureState {
    enum Mode { case idle, pending, swiping(SwipeAxis) }

    var mode: Mode = .idle
    var pendingDX = 0.0, pendingDY = 0.0
    var origin = CGPoint.zero
    let swipe = DockSwipe()

    var isActive: Bool { if case .idle = mode { return false }; return true }
    var didSwipe: Bool { if case .swiping = mode { return true }; return false }

    func begin(at p: CGPoint) {
        mode = .pending
        pendingDX = 0; pendingDY = 0
        origin = p
        CGAssociateMouseAndMouseCursorPosition(0)   // cursor stays put, deltas keep coming
    }

    /// Converts mouse movement (px) into a gesture offset delta along the given axis.
    private func gestureDelta(_ axis: SwipeAxis, dx: Double, dy: Double) -> Double {
        switch axis {
        case .horizontal: return (config.invertH ? -dx : dx) / config.distance
        case .vertical:   return (config.invertV ? dy : -dy) / config.distance
        }
    }

    func move(dx: Double, dy: Double) {
        switch mode {
        case .idle: return
        case .pending:
            pendingDX += dx; pendingDY += dy
            guard hypot(pendingDX, pendingDY) >= config.deadzone else { return }
            let axis: SwipeAxis = (abs(pendingDX) >= abs(pendingDY) || !config.vertical) ? .horizontal : .vertical
            mode = .swiping(axis)
            swipe.begin(axis, delta: gestureDelta(axis, dx: pendingDX, dy: pendingDY))
        case .swiping(let axis):
            swipe.change(gestureDelta(axis, dx: dx, dy: dy))
        }
    }

    /// Returns true if a gesture was performed (in which case the click is swallowed).
    func end() -> Bool {
        defer { mode = .idle; CGAssociateMouseAndMouseCursorPosition(1) }
        if didSwipe { swipe.end(); return true }
        return false
    }
}

let state = GestureState()
var eventTap: CFMachPort?
let eventSource = CGEventSource(stateID: .hidSystemState)

// MARK: - Event tap

func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        log("Event tap disabled by the system — re-enabling")
        if let eventTap { CGEvent.tapEnable(tap: eventTap, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    if event.getIntegerValueField(.eventSourceUserData) == kSyntheticMarker {
        return Unmanaged.passUnretained(event)
    }

    let button = event.getIntegerValueField(.mouseEventButtonNumber)
    guard button == config.button else { return Unmanaged.passUnretained(event) }

    switch type {
    case .otherMouseDown:
        state.begin(at: event.location)
        log("Button \(button + 1) down")
        return nil

    case .otherMouseDragged:
        guard state.isActive else { return Unmanaged.passUnretained(event) }
        state.move(dx: Double(event.getIntegerValueField(.mouseEventDeltaX)),
                   dy: Double(event.getIntegerValueField(.mouseEventDeltaY)))
        return nil

    case .otherMouseUp:
        guard state.isActive else { return Unmanaged.passUnretained(event) }
        let origin = state.origin
        let swiped = state.end()
        log("Button \(button + 1) up (gesture: \(swiped))")
        if !swiped && config.passthrough { replayClick(button: button, at: origin) }
        return nil

    default:
        return Unmanaged.passUnretained(event)
    }
}

func replayClick(button: Int64, at p: CGPoint) {
    let b = CGMouseButton(rawValue: UInt32(button)) ?? .center
    for t in [CGEventType.otherMouseDown, .otherMouseUp] {
        guard let e = CGEvent(mouseEventSource: eventSource, mouseType: t, mouseCursorPosition: p, mouseButton: b) else { continue }
        e.setIntegerValueField(.mouseEventButtonNumber, value: button)
        e.setIntegerValueField(.eventSourceUserData, value: kSyntheticMarker)
        e.post(tap: .cghidEventTap)
    }
}

// MARK: - Self-test (no mouse needed): swipes one Space over and back

@_silgen_name("CGSMainConnectionID") func CGSMainConnectionID() -> Int32
@_silgen_name("CGSGetActiveSpace") func CGSGetActiveSpace(_ cid: Int32) -> Int

func runSelfTest() -> Never {
    let cid = CGSMainConnectionID()
    let swipe = DockSwipe()

    func animate(direction: Double, done: @escaping () -> Void) {
        let steps = 30
        swipe.begin(.horizontal, delta: direction * 0.03)
        for i in 1...steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.012) {
                swipe.change(direction * 0.03)
                if i == steps { swipe.end(); DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: done) }
            }
        }
    }

    let start = CGSGetActiveSpace(cid)
    print("Active Space (ID): \(start). Swiping one way…")
    animate(direction: 1) {
        let mid = CGSGetActiveSpace(cid)
        print("After swipe: \(mid) → \(mid != start ? "✅ Space changed" : "❌ no change (maybe no Space in that direction)")")
        print("Swiping back…")
        animate(direction: -1) {
            let end = CGSGetActiveSpace(cid)
            print("After return: \(end) \(end == start ? "✅" : "")")
            exit(mid != start || end != start ? 0 : 2)
        }
    }
    CFRunLoopRun()
    exit(0)
}

// MARK: - Startup

func ensureAccessibility() {
    let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    guard !AXIsProcessTrustedWithOptions(opts) else { return }
    print("""
    ⚠️  Missing Accessibility permission.
       System Settings → Privacy & Security → Accessibility → enable MouseSwipe
       (or your terminal app, when running from a terminal).
    """)
    // macOS doesn't refresh the permission inside a running process, so waiting is pointless.
    // Exit instead; launchd (KeepAlive) restarts the program a few seconds later.
    // From a terminal: run it again after granting the permission.
    Thread.sleep(forTimeInterval: 5)
    exit(1)
}

ensureAccessibility()
if config.selftest { runSelfTest() }

let mask: CGEventMask =
    (1 << CGEventType.otherMouseDown.rawValue) |
    (1 << CGEventType.otherMouseUp.rawValue) |
    (1 << CGEventType.otherMouseDragged.rawValue)

guard let tap = CGEvent.tapCreate(
    tap: .cgSessionEventTap,
    place: .headInsertEventTap,
    options: .defaultTap,
    eventsOfInterest: mask,
    callback: { _, type, event, _ in handle(type, event) },
    userInfo: nil
) else {
    fail("Failed to create the event tap — check the Accessibility permission.")
}
eventTap = tap

let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)

for sig in [SIGINT, SIGTERM] {
    signal(sig) { _ in CGAssociateMouseAndMouseCursorPosition(1); exit(0) }
}

print("MouseSwipe is running: hold MOUSE_\(config.button + 1) and move the mouse. Ctrl+C to quit.")
CFRunLoopRun()
