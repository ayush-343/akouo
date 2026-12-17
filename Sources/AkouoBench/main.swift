import AkouoCore
import Foundation

let args = CommandLine.arguments
guard args.count == 4, args[1] == "record", let seconds = Double(args[2]) else {
    print("usage: akouo-bench record <seconds> <out.wav>")
    exit(2)
}

let recorder = MicrophoneRecorder(onLimitReached: {})
do { try recorder.start() } catch {
    print("microphone unavailable")
    exit(1)
}
Thread.sleep(forTimeInterval: seconds)
let samples = recorder.stop()

nonisolated(unsafe) var data = Data()
func put<T: FixedWidthInteger>(_ v: T) { data.append(contentsOf: withUnsafeBytes(of: v.littleEndian) { Array($0) }) }
let pcm = samples.map { Int16(max(-1, min(1, $0)) * 32767) }
data.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36 + pcm.count * 2))
data.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
put(UInt32(16_000)); put(UInt32(32_000)); put(UInt16(2)); put(UInt16(16))
data.append(contentsOf: Array("data".utf8)); put(UInt32(pcm.count * 2))
for s in pcm { put(s) }
try data.write(to: URL(fileURLWithPath: args[3]))
print("wrote \(samples.count) samples")
