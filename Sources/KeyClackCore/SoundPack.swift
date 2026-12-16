// Sound packs: a folder per style with a pack.json describing its sounds.
//
// Example pack.json:
//   { "name": "Clicky",
//     "down": ["down1.caf", "down2.caf"],   // required: generic key-down sounds
//     "up": ["up1.caf"],                    // optional: key-up sounds
//     "space": ["space.caf"], "enter": ["enter.caf"], "backspace": ["back.caf"] }
import Foundation

/// The parsed pack.json. `Codable` is Swift's built-in JSON.parse/stringify.
public struct PackManifest: Codable, Equatable, Sendable {
    public let name: String
    public let down: [String]
    public let up: [String]?
    public let space: [String]?
    public let enter: [String]?
    public let backspace: [String]?
}

public enum PackError: Error, Equatable {
    case noDownSounds
}

/// Parses pack.json. A pack must have at least one key-down sound.
public func loadManifest(data: Data) throws -> PackManifest {
    let m = try JSONDecoder().decode(PackManifest.self, from: data)
    guard !m.down.isEmpty else { throw PackError.noDownSounds }
    return m
}

/// Which files could play for this key. Special keys fall back to the
/// generic down sounds when the pack has none for them.
public func soundFiles(for c: KeyCategory, isDown: Bool, in m: PackManifest) -> [String] {
    guard isDown else { return m.up ?? [] }
    let special: [String]?
    switch c {
    case .space: special = m.space
    case .enter: special = m.enter
    case .backspace: special = m.backspace
    case .generic: special = nil
    }
    if let special, !special.isEmpty { return special }
    return m.down
}

/// Picks one file at random so fast typing doesn't sound robotic.
public func pickFile<R: RandomNumberGenerator>(_ files: [String], using rng: inout R) -> String? {
    files.randomElement(using: &rng)
}

/// Keeps the saved style if it still exists, otherwise uses the first one.
public func resolveStyle(saved: String?, available: [String]) -> String? {
    if let saved, available.contains(saved) { return saved }
    return available.first
}

/// Volume is always between 0 (silent) and 1 (full).
public func clampVolume(_ v: Double) -> Float {
    Float(min(max(v, 0), 1))
}

/// Hands out audio player slots in turn (0, 1, 2, 0, 1, …) so a new click
/// never cuts off one that is still playing.
public struct PlayerPool: Sendable {
    private let size: Int
    private var index = 0

    public init(size: Int) {
        precondition(size > 0, "PlayerPool needs at least one player")
        self.size = size
    }

    public mutating func next() -> Int {
        defer { index = (index + 1) % size }
        return index
    }
}

/// Tracks typing activity so the audio engine can switch off when you stop typing.
/// A running audio engine keeps the Mac from idle-sleeping and costs battery,
/// so KeyClack only keeps it on while keys are being pressed.
public struct IdleTracker: Sendable {
    public let timeout: Double
    private var last: Double?

    public init(timeout: Double) {
        self.timeout = timeout
    }

    public mutating func noteActivity(at time: Double) {
        last = time
    }

    /// True before the first key press, or once `timeout` seconds have passed since the last one.
    public func isIdle(at time: Double) -> Bool {
        guard let last else { return true }
        return time - last >= timeout
    }
}

/// The order to try loading styles in: the preferred one first (if it exists),
/// then every other style, so one broken pack never leaves the app silent.
public func stylesToTry(preferred: String, available: [String]) -> [String] {
    guard available.contains(preferred) else { return available }
    return [preferred] + available.filter { $0 != preferred }
}
