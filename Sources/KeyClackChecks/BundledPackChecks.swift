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
            check(isCredited(file: f, style: style, credits: credits), "\(style)/\(f) is credited on its pack line")
        }
    }
}

/// True if `file` appears as a whole word on the pack's own credits line: "- **<style>:** …".
func isCredited(file: String, style: String, credits: String) -> Bool {
    let prefix = "- **\(style):**"
    guard let line = credits.split(separator: "\n").first(where: { $0.hasPrefix(prefix) }) else { return false }
    let words = line.dropFirst(prefix.count).split(whereSeparator: { " ,`".contains($0) })
    return words.contains { $0 == file }
}

/// A 48 kHz stereo file must load as 44.1 kHz mono when the pack's format is 44.1 kHz mono.
func checkAudioConversion() {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("keyclack-48k-stereo.caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let srcFormat = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
    let frames: AVAudioFrameCount = 4800 // 0.1 s
    let buf = AVAudioPCMBuffer(pcmFormat: srcFormat, frameCapacity: frames)!
    buf.frameLength = frames
    for ch in 0..<2 { for i in 0..<Int(frames) { buf.floatChannelData![ch][i] = sin(Float(i) * 0.05) * 0.5 } }
    do {
        let file = try AVAudioFile(forWriting: url, settings: srcFormat.settings)
        try file.write(from: buf)
    } catch { check(false, "could write test audio file"); return }

    let packFormat = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    guard let converted = try? loadBuffer(url: url, as: packFormat) else { check(false, "48 kHz stereo file loads"); return }
    check(converted.format.sampleRate == 44100 && converted.format.channelCount == 1, "48 kHz stereo converted to 44.1 kHz mono")
    check(abs(Int(converted.frameLength) - 4410) < 200, "converted length matches 0.1 s (got \(converted.frameLength) frames)")
    let peak = (0..<Int(converted.frameLength)).map { abs(converted.floatChannelData![0][$0]) }.max() ?? 0
    check(peak > 0.3, "converted audio isn't silent")
    let untouched = try? loadBuffer(url: url, as: nil)
    check(untouched?.format.sampleRate == 48000 && untouched?.format.channelCount == 2, "no target format keeps the file as-is")
}
