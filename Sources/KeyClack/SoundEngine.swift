// Plays the click sounds with very low delay.
//
// All sounds of the current style are decoded into memory up front. A pool of
// 16 players takes turns, so fast typing makes overlapping clicks instead of
// cutting the previous one off.
//
// The engine only runs while you type: it starts on a key press and stops after
// 10 seconds without one, so an idle Mac can still sleep and save battery.
import AVFoundation
import KeyClackCore

@MainActor
final class SoundEngine {
    private static let playerCount = 16

    private var engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var configObserver: NSObjectProtocol?
    private var pool = PlayerPool(size: SoundEngine.playerCount)
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var manifest: PackManifest?
    private var format: AVAudioFormat?
    private var rng = SystemRandomNumberGenerator()
    private var active = true
    private var idle = IdleTracker(timeout: 10)
    private var idleTimer: Timer?

    var volume: Float = 0.7 {
        didSet { engine.mainMixerNode.outputVolume = volume }
    }

    init() {
        attachPlayers()
    }

    /// Replaces the audio engine and its players with brand-new ones, bound to
    /// whatever the output device is now. Used after the Mac wakes from sleep,
    /// when the old engine can stay tied to a speaker that was reset.
    func rebuild() {
        stopEngine()
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        for p in players { engine.detach(p) }
        engine = AVAudioEngine()
        players = []
        attachPlayers()
        restart()
    }

    private func attachPlayers() {
        for _ in 0..<Self.playerCount {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            players.append(p)
        }
        // Headphones plugged in / output device changed: the engine stops itself,
        // so reconnect and start it again.
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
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
            // Every buffer must match the players' format, so later files are
            // converted to the first file's format. Any failure aborts the whole
            // load and leaves the previous pack playing.
            let buf = try loadBuffer(url: packFolder.appendingPathComponent(name), as: firstFormat)
            if firstFormat == nil { firstFormat = buf.format }
            loaded[name] = buf
        }
        manifest = m
        buffers = loaded
        format = firstFormat
        restart()
    }

    /// Forgets the current pack (used when no pack can be loaded).
    func unload() {
        stopEngine()
        manifest = nil
        buffers = [:]
    }

    /// Switches audio output off entirely while sounds are off.
    func setActive(_ on: Bool) {
        active = on
        if !on { stopEngine() }
    }

    func play(category: KeyCategory, isDown: Bool) {
        guard active, let m = manifest,
              let name = pickFile(soundFiles(for: category, isDown: isDown, in: m), using: &rng),
              let buf = buffers[name] else { return }
        idle.noteActivity(at: ProcessInfo.processInfo.systemUptime)
        // Start (or retry starting) the engine on demand.
        if !engine.isRunning {
            do { try engine.start() } catch {
                // The engine may be stuck on an output that no longer exists: build a fresh one once.
                rebuild()
                do { try engine.start() } catch { return }
            }
            startIdleTimer()
        }
        let player = players[pool.next()]
        // `.interrupts` replaces whatever this (oldest) player still had queued.
        player.scheduleBuffer(buf, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
    }

    /// Reconnects the players (after loading a pack or an output-device change).
    /// The engine itself starts again on the next key press.
    private func restart() {
        stopEngine()
        if let format {
            for p in players {
                engine.disconnectNodeOutput(p)
                engine.connect(p, to: engine.mainMixerNode, format: format)
            }
            engine.prepare() // pre-allocate so the next start is quick
        }
        engine.mainMixerNode.outputVolume = volume
    }

    private func stopEngine() {
        idleTimer?.invalidate()
        idleTimer = nil
        // Stop the players too. Stopping only the engine leaves each player saying
        // `isPlaying == true` while it is actually frozen, so `play()` is skipped
        // on the next key press and every sound after the first idle pause is lost.
        for p in players { p.stop() }
        engine.stop()
    }

    /// Checks every 2 seconds whether typing has stopped; if so, stops the engine.
    private func startIdleTimer() {
        idleTimer?.invalidate()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.idle.isIdle(at: ProcessInfo.processInfo.systemUptime) { self.stopEngine() }
            }
        }
        timer.tolerance = 1 // let macOS batch wake-ups to save energy
        RunLoop.main.add(timer, forMode: .common)
        idleTimer = timer
    }
}
