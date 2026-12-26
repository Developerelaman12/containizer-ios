import GameController
import SwiftUI

@main
struct ContainizerApp: App {
    @State private var model = AppModel()
    /// Covers the app while the list of games is being read.
    @State private var intro = true
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            ZStack {
                // It is taller than what the keyboard leaves free, and it must not push the game over it out of the screen.
                MainScreen(model: model).frame(minHeight: 0)
                if let session = model.session {
                    GameScreen(session: session, close: model.endSession).id(ObjectIdentifier(session))
                }
                if intro { Intro { intro = false } }
            }
            // A gamepad is for the game. Otherwise its stick would walk over the buttons of the app too.
            .handlesGameControllerEvents(matching: .gamepad)
            .preferredColorScheme(.light)
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
            .task { await model.start() }
            .onChange(of: phase) {
                if phase == .active { Task { await model.refresh() } }
            }
        }
    }
}
