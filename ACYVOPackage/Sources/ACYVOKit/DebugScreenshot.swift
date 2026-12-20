import AppKit
import Foundation

/// Development aid: when the app is launched with `-ACYVOSelfScreenshot YES`, it saves a picture of its own
/// windows to its temporary folder. Used by the CI build to check the real window without a person.
@MainActor
enum DebugScreenshot {
    static var isRequested: Bool {
        UserDefaults.standard.bool(forKey: "ACYVOSelfScreenshot")
    }

    static func captureWindows() {
        let directory = FileManager.default.temporaryDirectory
        var report = "directory: " + directory.path + "\n"
        report += "windows: " + String(NSApp.windows.count) + "\n"
        if let screen = NSScreen.main {
            report += "screen: " + String(describing: screen.frame) + "\n"
        }
        for (index, window) in NSApp.windows.enumerated() {
            report += String(index) + ": visible=" + String(window.isVisible)
                + " frame=" + String(describing: window.frame)
                + " title=" + window.title + "\n"
            guard let view = window.contentView?.superview ?? window.contentView else { continue }
            let bounds = view.bounds
            guard bounds.width > 0, bounds.height > 0,
                  let bitmap = view.bitmapImageRepForCachingDisplay(in: bounds) else { continue }
            view.cacheDisplay(in: bounds, to: bitmap)
            if let data = bitmap.representation(using: .png, properties: [:]) {
                try? data.write(to: directory.appendingPathComponent("acyvo-window-" + String(index) + ".png"))
            }
        }
        try? report.write(to: directory.appendingPathComponent("acyvo-windows.txt"), atomically: true, encoding: .utf8)
    }
}
