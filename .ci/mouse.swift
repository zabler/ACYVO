import CoreGraphics
import Foundation

// CI helper: moves the pointer on screen and optionally clicks.
// Usage: mouse move|click|double <x> <y>
//        mouse path <x1> <y1> <x2> <y2> <milliseconds>   (straight line, like a hand moving)
let arguments = CommandLine.arguments

func post(_ type: CGEventType, at point: CGPoint) {
    guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left) else {
        print("could not create event")
        exit(1)
    }
    event.post(tap: .cghidEventTap)
}

if arguments.count == 7, arguments[1] == "path",
   let x1 = Double(arguments[2]), let y1 = Double(arguments[3]),
   let x2 = Double(arguments[4]), let y2 = Double(arguments[5]),
   let milliseconds = Double(arguments[6]) {
    let steps = max(2, Int(milliseconds / 10))
    for step in 0...steps {
        let t = Double(step) / Double(steps)
        post(.mouseMoved, at: CGPoint(x: x1 + (x2 - x1) * t, y: y1 + (y2 - y1) * t))
        usleep(10_000)
    }
    exit(0)
}

guard arguments.count == 4, let x = Double(arguments[2]), let y = Double(arguments[3]) else {
    print("usage: mouse move|click x y | mouse path x1 y1 x2 y2 ms")
    exit(2)
}

let target = CGPoint(x: x, y: y)
// Approach in small steps so hover tracking notices the pointer entering.
for step in stride(from: 12.0, through: 0.0, by: -3.0) {
    post(.mouseMoved, at: CGPoint(x: x - step, y: y))
    usleep(40_000)
}
if arguments[1] == "click" {
    usleep(150_000)
    post(.leftMouseDown, at: target)
    usleep(80_000)
    post(.leftMouseUp, at: target)
}
if arguments[1] == "double" {
    usleep(150_000)
    for clickState in [Int64(1), Int64(2)] {
        for type in [CGEventType.leftMouseDown, CGEventType.leftMouseUp] {
            guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: target, mouseButton: .left) else { continue }
            event.setIntegerValueField(.mouseEventClickState, value: clickState)
            event.post(tap: .cghidEventTap)
            usleep(40_000)
        }
        usleep(60_000)
    }
}
