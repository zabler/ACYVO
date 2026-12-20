import SwiftUI
import ACYVOKit

/// App entry point. Everything else lives in the ACYVOPackage Swift package.
@main
struct ACYVOApp: App {
    @StateObject private var model = AppModel.live()

    var body: some Scene {
        Window("ACYVO", id: "main") {
            RootView(model: model)
                .frame(minWidth: 900, minHeight: 560)
        }
        .defaultSize(width: 1440, height: 900)
        .commands {
            ACYVOCommands(model: model)
        }
    }
}
