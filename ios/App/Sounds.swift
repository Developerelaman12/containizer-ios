import AVFoundation

/// The sounds of the app itself. The silent mode of the iPhone silences them too, and music of another app goes on.
/// They work on a thread of their own: iOS sometimes needs a moment to switch the sound on.
final class Sounds: @unchecked Sendable {
    /// Files of the app. Without them it is just silent.
    enum Sound: String {
        case night = "sound-night.m4a"
        /// Another game is chosen.
        case next = "sound-next.wav"
        /// A game is started.
        case play = "sound-play.wav"
        case opening = "sound-opening.m4a"

        fileprivate var volume: Float {
            switch self {
            case .night: return 0.22
            case .next: return 0.7
            case .play: return 1
            case .opening: return 0.8
            }
        }
    }

    private let queue = DispatchQueue(label: "app.containizer.sounds", qos: .userInitiated)
    private var short: [AVAudioPlayer] = []
    private var night: AVAudioPlayer?
    private var opening: AVAudioPlayer?
    private var music = false

    func play(_ sound: Sound) {
        queue.async { [self] in
            take()
            // A new one every time: a quick hand must not cut the last sound off.
            short.removeAll { !$0.isPlaying }
            guard let player = player(sound, sound.volume) else { return }
            short.append(player)
            player.play()
        }
    }

    /// The first sound of the app needs a moment, so it gets ready before the opening moves.
    func prepareOpening() {
        queue.async { [self] in
            take()
            opening = player(.opening, Sound.opening.volume)
            opening?.prepareToPlay()
        }
    }

    /// The pictures do not wait for the sound. If it is late, it leaves out what they have already shown.
    func playOpening() {
        let asked = Date()
        queue.async { [self] in
            opening?.currentTime = Date().timeIntervalSince(asked)
            opening?.play()
        }
    }

    /// For a player who skips the opening.
    func stopOpening() {
        queue.async { [self] in
            opening?.setVolume(0, fadeDuration: 0.2)
            queue.asyncAfter(deadline: .now() + 0.25) { [self] in opening?.stop() }
        }
    }

    /// The music of the night comes and goes slowly, and starts again where it has stopped.
    func setMusic(_ on: Bool) {
        queue.async { [self] in
            guard on != music else { return }
            music = on
            if on {
                // The player listens to something else.
                guard !AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint else { return }
                take()
                night = night ?? player(.night, 0)
                night?.numberOfLoops = -1
                night?.play()
                night?.setVolume(Sound.night.volume, fadeDuration: 3)
            } else {
                night?.setVolume(0, fadeDuration: 0.8)
                queue.asyncAfter(deadline: .now() + 0.9) { [self] in if !music { night?.pause() } }
            }
        }
    }

    private func player(_ sound: Sound, _ volume: Float) -> AVAudioPlayer? {
        guard let file = Bundle.main.url(forResource: sound.rawValue, withExtension: nil) else { return nil }
        let player = try? AVAudioPlayer(contentsOf: file)
        player?.volume = volume
        return player
    }

    /// Asked for every time, because a game uses the sound of the phone in its own way.
    private func take() { try? AVAudioSession.sharedInstance().setCategory(.ambient) }
}
