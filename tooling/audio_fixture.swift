// Native Apple audio interoperability fixture. Synthesized sine only, no microphone/data.
import AVFoundation
import Foundation

let folder = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "audio-fixtures", isDirectory: true)
if CommandLine.arguments.dropFirst().first == "--inspect" {
  let url = URL(fileURLWithPath: CommandLine.arguments[2])
  let file = try AVAudioFile(forReading: url)
  let seconds = Double(file.length) / file.fileFormat.sampleRate
  guard seconds > 5 && seconds < 7 else { fatalError("Compacted CAF duration invalid") }
  print("Apple successfully read compacted synthesized CAF, seconds=\(seconds)")
  exit(0)
}
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for (name, codec, bitrate, rate) in [("apple-opus.caf", kAudioFormatOpus, 16000, 48000.0), ("apple-aac.m4a", kAudioFormatMPEG4AAC, 24000, 24000.0)] {
  fputs("Encoding native fixture \(name), rate=\(rate), bitrate=\(bitrate)\n", stderr)
  let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)!
  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate * 6))!
  buffer.frameLength = buffer.frameCapacity
  for frame in 0..<Int(buffer.frameLength) {
    buffer.floatChannelData![0][frame] = 0.1 * Float(sin(2 * Double.pi * 440 * Double(frame) / rate))
  }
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
