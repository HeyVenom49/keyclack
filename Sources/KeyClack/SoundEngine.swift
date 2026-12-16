// Plays the click sounds with very low delay.
//
// All sounds of the current style are decoded into memory up front. A pool of
// 16 players takes turns, so fast typing makes overlapping clicks instead of
// cutting the previous one off.
import AVFoundation
import KeyClackCore

@MainActor
final class SoundEngine {
    private static let playerCount = 16

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var pool = PlayerPool(size: SoundEngine.playerCount)
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var manifest: PackManifest?
    private var format: AVAudioFormat?
    private var rng = SystemRandomNumberGenerator()
    private var active = true

    var volume: Float = 0.7 {
        didSet { engine.mainMixerNode.outputVolume = volume }
    }

    init() {
        for _ in 0..<Self.playerCount {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            players.append(p)
        }
        // Headphones plugged in / output device changed: the engine stops itself,
        // so reconnect and start it again.
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                               object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.restart() }
        }
    }

    /// Loads a style folder (pack.json + audio files) into memory.
    func load(packFolder: URL) throws {
        let m = try loadManifest(data: Data(contentsOf: packFolder.appendingPathComponent("pack.json")))
        let names = Set(m.down + (m.up ?? []) + (m.space ?? []) + (m.enter ?? []) + (m.backspace ?? []))
        var loaded: [String: AVAudioPCMBuffer] = [:]
        var firstFormat: AVAudioFormat?
        for name in names.sorted() {
            let file = try AVAudioFile(forReading: packFolder.appendingPathComponent(name))
            guard let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                             frameCapacity: AVAudioFrameCount(file.length)) else { continue }
            try file.read(into: buf)
            // Every buffer must match the players' format, or playback would crash.
            if firstFormat == nil { firstFormat = buf.format }
            if buf.format == firstFormat { loaded[name] = buf }
        }
        manifest = m
        buffers = loaded
        format = firstFormat
        restart()
    }

    /// Pauses audio output entirely while sounds are off (saves battery).
    func setActive(_ on: Bool) {
        active = on
        if on { restart() } else { engine.pause() }
    }

    func play(category: KeyCategory, isDown: Bool) {
        guard active, engine.isRunning, let m = manifest,
              let name = pickFile(soundFiles(for: category, isDown: isDown, in: m), using: &rng),
              let buf = buffers[name] else { return }
        let player = players[pool.next()]
        // `.interrupts` replaces whatever this (oldest) player still had queued.
        player.scheduleBuffer(buf, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
    }

    private func restart() {
        engine.stop()
        if let format {
            for p in players {
                engine.disconnectNodeOutput(p)
                engine.connect(p, to: engine.mainMixerNode, format: format)
            }
        }
        engine.mainMixerNode.outputVolume = volume
        guard active, format != nil else { return }
        try? engine.start()
    }
}
