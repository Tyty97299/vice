import AVFoundation
import Foundation

/// Procedural two-tone police siren. The loop is synthesised on device and
/// played through AVAudioEngine; there are no audio files or network calls.
/// Uses the ambient category so the silent switch and user music are respected.
final class SirenAudio {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var buffer: AVAudioPCMBuffer?
    private var configured = false
    private var playing = false

    init() {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100.0, channels: 1) else {
            return
        }
        let duration: Double = 1.6
        let frameCount = AVAudioFrameCount(format.sampleRate * duration)
        guard let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = pcm.floatChannelData?[0] else {
            return
        }
        pcm.frameLength = frameCount
        let sampleRate = Float(format.sampleRate)
        var phase: Float = 0.0
        let twoPi = 2.0 * Float.pi
        for index in 0..<Int(frameCount) {
            let t = Float(index) / sampleRate
            let segment = Int(t / 0.4)
            let local = t - Float(segment) * 0.4
            let high = segment % 2 == 0
            let baseFrequency: Float = high ? 865.0 : 625.0
            let frequency = baseFrequency + sinf(local * 12.0) * 42.0
            phase += twoPi * frequency / sampleRate
            let attack = min(1.0, local / 0.025)
            let release = min(1.0, (0.4 - local) / 0.025)
            let envelope = max(0.0, min(attack, release))
            let tone = sinf(phase) + 0.28 * sinf(phase * 2.0) + 0.12 * sinf(phase * 3.0)
            channel[index] = tone * 0.26 * envelope
        }
        self.buffer = pcm
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.0
        configured = true
    }

    /// Starts, updates volume, or stops the siren loop. Safe to call every frame.
    func update(active: Bool, level: Float = 0.55) {
        guard configured else { return }
        if active {
            if !playing {
                playing = start()
            }
            if playing {
                engine.mainMixerNode.outputVolume = max(0.0, min(1.0, level.isFinite ? level : 0.55))
            }
        } else if playing {
            player.stop()
            engine.pause()
            engine.mainMixerNode.outputVolume = 0.0
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            playing = false
        }
    }

    private func start() -> Bool {
        guard let buffer = buffer else { return false }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            if !engine.isRunning {
                try engine.start()
            }
            player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
            player.play()
            return true
        } catch {
            return false
        }
    }

    deinit {
        player.stop()
        if engine.isRunning {
            engine.stop()
        }
    }
}
