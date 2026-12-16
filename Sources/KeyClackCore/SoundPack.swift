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
