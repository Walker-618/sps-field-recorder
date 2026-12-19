// Native Apple audio interoperability fixture. Synthesized sine only, no microphone/data.
import AVFoundation
import Foundation

let folder = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "audio-fixtures", isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
let rate = 48000.0
let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)!
let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate * 6))!
buffer.frameLength = buffer.frameCapacity
for frame in 0..<Int(buffer.frameLength) {
  buffer.floatChannelData![0][frame] = 0.1 * Float(sin(2 * Double.pi * 440 * Double(frame) / rate))
}
for (name, codec, bitrate) in [("apple-opus.caf", kAudioFormatOpus, 16000), ("apple-aac.m4a", kAudioFormatMPEG4AAC, 24000)] {
  let url = folder.appendingPathComponent(name)
  do {
    let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: codec, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: bitrate], commonFormat: .pcmFormatFloat32, interleaved: false)
    try file.write(from: buffer)
  }
  let decoded = try AVAudioFile(forReading: url)
  let seconds = Double(decoded.length) / decoded.fileFormat.sampleRate
  guard seconds > 5 && seconds < 7 else { fatalError("Native fixture duration invalid") }
  print("Verified native synthesized fixture \(name), seconds=\(seconds)")
}
