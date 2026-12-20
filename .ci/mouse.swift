import CoreGraphics
import Foundation

// CI helper: moves the pointer to a screen position and optionally clicks.
// Usage: mouse move|click <x> <y>
let arguments = CommandLine.arguments
guard arguments.count == 4, let x = Double(arguments[2]), let y = Double(arguments[3]) else {
    print("usage: mouse move|click x y")
    exit(2)
}

func post(_ type: CGEventType, at point: CGPoint) {
    guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left) else {
        print("could not create event")
        exit(1)
    }
    event.post(tap: .cghidEventTap)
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
