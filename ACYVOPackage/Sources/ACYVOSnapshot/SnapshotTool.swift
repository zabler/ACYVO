import Foundation
import ACYVOKit

/// Usage: `swift run ACYVOSnapshot <output directory>`
@main
struct SnapshotTool {
    @MainActor
    static func main() {
        let arguments = CommandLine.arguments
        let path = arguments.count > 1 ? arguments[1] : "snapshots"
        do {
            try SnapshotRunner.run(outputDirectory: URL(fileURLWithPath: path, isDirectory: true))
        } catch {
            FileHandle.standardError.write(Data(("snapshot failed: " + String(describing: error) + "\n").utf8))
            exit(1)
        }
    }
}
