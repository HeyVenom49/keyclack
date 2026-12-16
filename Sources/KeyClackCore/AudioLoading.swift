// Loads a sound file into memory, converting it to the pack's audio format.
// All players share one format, so a file recorded differently (e.g. 48 kHz
// stereo) is converted instead of being skipped.
import AVFoundation

public enum AudioLoadError: Error {
    case cannotAllocate, conversionFailed
}

/// Reads `url` into a buffer. If `target` is given and differs from the file's
/// format, the audio is converted (sample rate and channels, stereo mixed to mono).
public func loadBuffer(url: URL, as target: AVAudioFormat?) throws -> AVAudioPCMBuffer {
    let file = try AVAudioFile(forReading: url)
    let source = file.processingFormat
    guard let raw = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(file.length)) else {
        throw AudioLoadError.cannotAllocate
    }
    try file.read(into: raw)
    guard let target, target != source else { return raw }

    guard let converter = AVAudioConverter(from: source, to: target) else { throw AudioLoadError.conversionFailed }
    converter.downmix = true
    let capacity = AVAudioFrameCount(Double(raw.frameLength) * target.sampleRate / source.sampleRate) + 1024
    guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { throw AudioLoadError.cannotAllocate }
    var handedOver = false
    var error: NSError?
    let status = converter.convert(to: out, error: &error) { _, inputStatus in
        if handedOver { inputStatus.pointee = .endOfStream; return nil }
        handedOver = true
        inputStatus.pointee = .haveData
        return raw
    }
    if status == .error { throw error ?? AudioLoadError.conversionFailed }
    return out
}
