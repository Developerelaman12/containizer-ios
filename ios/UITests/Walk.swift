import XCTest

/// What every walk through the app can do. The script that starts it says where the pictures belong.
class Walk: XCTestCase {
    @MainActor private(set) var app: XCUIApplication!
    /// The buttons over a game are drawn, so they are found by their place.
    @MainActor private(set) var controls: Controls!
    @MainActor private var pictures = 0

    @MainActor
    func open(arguments: [String] = [], environment: [String: String] = [:]) throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launchEnvironment = environment
        app.launch()
        try picture("opening")
        // A touch skips what is left of it.
        app.tap()
        controls = Controls { _ in }
        // The sides of the screen are cut by the camera.
        controls.resize(app.frame.width, app.frame.height, left: 47, right: 47)
    }

    /// Waits for a button and presses it.
    @MainActor
    func tap(_ name: String) throws {
        let button = app.buttons[name].firstMatch
        try wait(for: button)
        button.tap()
    }

    /// Touches a place on the screen, which is not a button for iOS.
    @MainActor
    func touch(_ x: Double, _ y: Double) {
        sleep(1)
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).tap()
    }

    @MainActor
    func touch(_ service: Service) { touch(controls.services[service]!) }

    /// Touches the button over a game that presses this key.
    @MainActor
    func touch(key: Int) { touch(controls.circle(Pad.standard.first { $0.key == key }!)) }

    @MainActor
    private func touch(_ circle: Circle) { touch(circle.x, circle.y) }

    /// Waits for a part of any text and takes a picture.
    @MainActor
    func see(_ text: String, _ name: String) throws {
        try wait(for: app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch)
        try picture(name)
    }

    @MainActor
    func wait(for element: XCUIElement) throws {
        if !element.waitForExistence(timeout: 60) { try stop("There is no \(element)") }
    }

    /// Waits until something is gone.
    @MainActor
    func wait(without element: XCUIElement, for seconds: Double = 60) throws {
        if !element.waitForNonExistence(timeout: seconds) { try stop("There is still \(element)") }
    }

    @MainActor
    private func stop(_ why: String) throws {
        try picture("stopped here")
        XCTFail(why)
    }

    @MainActor
    func picture(_ name: String) throws {
        // Let everything that moves come to its place.
        sleep(1)
        pictures += 1
        let image = XCUIScreen.main.screenshot().image
        // Drawn again: the file by itself does not know how the phone is turned.
        let data = UIGraphicsImageRenderer(size: image.size).pngData { _ in image.draw(at: .zero) }
        let folder = try XCTUnwrap(ProcessInfo.processInfo.environment["PICTURES"])
        try data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(String(format: "%02d %@.png", pictures, name)))
    }
}
