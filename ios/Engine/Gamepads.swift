import GameController

/// Gamepads that are connected to the iPhone. For Windows each of them is a gamepad of an Xbox.
@MainActor
final class Gamepads {
    /// Whoever came first is the first player.
    private var players: [GCController] = []

    init() {
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.look() }
            }
        }
        look()
        // Sometimes iOS puts a new object in the place of a gamepad, and the sticks of the old one stand still.
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
    }

    /// Nothing is pressed while the player is away.
    func setAway(_ away: Bool) {
        guard away else { return look() }
        var still = winios_gamepad()
        still.connected = 1
        for place in players.indices { winios_gamepad_set_state(Int32(place), &still) }
    }

    private func look() {
        let here = GCController.controllers().filter { $0.extendedGamepad != nil }
        // The next player moves up when a gamepad is gone: many games listen only to the first one.
        players = players.filter { here.contains($0) } + here.filter { !players.contains($0) }
        for place in 0..<WINIOS_GAMEPAD_MAX {
            if place < players.count { Self.follow(players[Int(place)], place) } else { winios_gamepad_set_state(place, nil) }
        }
    }

    nonisolated private static let queue = DispatchQueue(label: "gamepads", qos: .userInteractive)

    nonisolated private static func follow(_ gamepad: GCController, _ place: Int32) {
        guard let pad = gamepad.extendedGamepad else { return }
        gamepad.handlerQueue = queue
        pad.valueChangedHandler = { pad, _ in tell(pad, place) }
        tell(pad, place)
    }

    nonisolated private static func tell(_ pad: GCExtendedGamepad, _ place: Int32) {
        // On a gamepad of Nintendo A and B, X and Y have changed places, and games mean the place.
        let turned = pad.controller?.productCategory.contains("Switch Pro") == true
        let buttons: [(button: GCControllerButtonInput?, bit: UInt16)] = [
            (pad.dpad.up, 0x0001), (pad.dpad.down, 0x0002), (pad.dpad.left, 0x0004), (pad.dpad.right, 0x0008),
            (pad.buttonMenu, 0x0010), (pad.buttonOptions, 0x0020),
            (pad.leftThumbstickButton, 0x0040), (pad.rightThumbstickButton, 0x0080),
            (pad.leftShoulder, 0x0100), (pad.rightShoulder, 0x0200),
            (pad.buttonA, turned ? 0x2000 : 0x1000), (pad.buttonB, turned ? 0x1000 : 0x2000),
            (pad.buttonX, turned ? 0x8000 : 0x4000), (pad.buttonY, turned ? 0x4000 : 0x8000),
        ]
        func stick(_ axis: GCControllerAxisInput) -> Int16 { Int16(max(-1, min(1, axis.value)) * 32767) }
        func trigger(_ button: GCControllerButtonInput) -> UInt8 { UInt8(max(0, min(1, button.value)) * 255) }
        var state = winios_gamepad()
        state.connected = 1
        for (button, bit) in buttons where button?.isPressed == true { state.buttons |= bit }
        (state.left_trigger, state.right_trigger) = (trigger(pad.leftTrigger), trigger(pad.rightTrigger))
        (state.lx, state.ly) = (stick(pad.leftThumbstick.xAxis), stick(pad.leftThumbstick.yAxis))
        (state.rx, state.ry) = (stick(pad.rightThumbstick.xAxis), stick(pad.rightThumbstick.yAxis))
        winios_gamepad_set_state(place, &state)
    }
}
