// Checks the real sound packs in the repo's Sounds/ folder.
import AVFoundation
import Foundation
import KeyClackCore

func checkBundledPacks(root: URL) {
    let fm = FileManager.default
    let styles = ((try? fm.contentsOfDirectory(atPath: root.path)) ?? [])
        .filter { var dir: ObjCBool = false
                  return fm.fileExists(atPath: root.appendingPathComponent($0).path, isDirectory: &dir) && dir.boolValue }
        .sorted()
    check(styles.count >= 2, "at least 2 bundled packs (found \(styles.count))")
    let credits = (try? String(contentsOf: root.appendingPathComponent("CREDITS.md"), encoding: .utf8)) ?? ""
    check(!credits.isEmpty, "Sounds/CREDITS.md exists")

    for style in styles {
        let dir = root.appendingPathComponent(style)
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("pack.json")),
              let m = try? loadManifest(data: data) else {
            check(false, "\(style)/pack.json loads"); continue
        }
        check(m.name == style, "\(style): name matches folder")
        let files = Set(m.down + (m.up ?? []) + (m.space ?? []) + (m.enter ?? []) + (m.backspace ?? []))
        for f in files.sorted() {
            let url = dir.appendingPathComponent(f)
            guard let af = try? AVAudioFile(forReading: url) else { check(false, "\(style)/\(f) is readable audio"); continue }
            check(af.fileFormat.sampleRate == 44100 && af.fileFormat.channelCount == 1, "\(style)/\(f) is 44.1 kHz mono")
            check(Double(af.length) / 44100 < 0.4, "\(style)/\(f) is shorter than 0.4 s")
            check(credits.contains(f), "\(style)/\(f) is credited")
        }
    }
}
