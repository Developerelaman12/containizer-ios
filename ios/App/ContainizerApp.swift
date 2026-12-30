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
                // In another language every text is a new one.
                MainScreen(model: model).id(model.language).frame(minHeight: 0)
                if let session = model.session {
                    GameScreen(session: session, art: model.art, cover: model.cover, night: model.night, close: model.endSession).id(ObjectIdentifier(session))
                        .transition(.asymmetric(insertion: .opacity, removal: .identity))
                }
                if intro { Intro(night: model.night) { intro = false } }
            }
            .animation(.easeOut(duration: 0.35), value: model.session == nil)
            // A gamepad is for the game. Otherwise its stick would walk over the buttons of the app too.
            .handlesGameControllerEvents(matching: .gamepad)
            .preferredColorScheme(model.night ? .dark : .light)
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
            .task {
                model.askForRepairs()
                await model.start()
            }
            .onOpenURL { model.open($0) }
            #if !ENGINE
            // The walk through the screens cannot pass a file on.
            .task { ProcessInfo.processInfo.environment["ARCHIVE"].map { model.open(model.places.documents.appendingPathComponent($0)) } }
            #endif
            .task {
                while !Task.isCancelled {
                    model.lookAtClock()
                    try? await Task.sleep(for: .seconds(20))
                }
            }
            .onChange(of: model.hasMusic && phase == .active, initial: true) { _, on in model.sounds.setMusic(on) }
            .onChange(of: phase) {
                if phase == .active {
                    model.askForRepairs()
                    Task {
                        await model.refresh()
                        // The first time it is a part of the start.
                        if !model.loading { await model.renewal.look() }
                    }
                }
            }
        }
    }
}
