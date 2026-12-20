// Measures with the microphone how audible each pattern is (dB above room noise)
// at 8 / 18 / 35 / 60 % strength. Put the Mac on a table and keep quiet.
// Usage: measure [--new] [--only NAME] [--passes N]   (--new: only patterns without a value yet)
import AVFoundation

let out = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support/TrackFeel/loudness.json")
var result = (try? JSONDecoder().decode([String: [Double]].self, from: Data(contentsOf: out))) ?? [:]
let onlyNew = CommandLine.arguments.contains("--new")
let only = CommandLine.arguments.drop { $0 != "--only" }.dropFirst().first   // --only NAME

let lock = NSLock()
var peaks: [(time: Double, peak: Float)] = []
let engine = AVAudioEngine()
let input = engine.inputNode

// Always use the Mac's built-in microphone, even if e.g. AirPods are connected.
func builtInMic() -> AudioDeviceID? {
    var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var size = UInt32(0)
    AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size)
    var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids)
    return ids.first { id in
        var transport = UInt32(0), tsize = UInt32(4), ssize = UInt32(0)
        var t = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyTransportType, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(id, &t, 0, nil, &tsize, &transport)
        var st = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyDataSize(id, &st, 0, nil, &ssize)
        return transport == kAudioDeviceTransportTypeBuiltIn && ssize > 0
    }
}
if var mic = builtInMic(), let unit = input.audioUnit {
    AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &mic, UInt32(MemoryLayout<AudioDeviceID>.size))
}
let rate = input.outputFormat(forBus: 0).sampleRate
input.installTap(onBus: 0, bufferSize: 256, format: input.outputFormat(forBus: 0)) { buffer, _ in
    guard let samples = buffer.floatChannelData?[0] else { return }
    let start = CFAbsoluteTimeGetCurrent() - Double(buffer.frameLength) / rate
    let block = max(1, Int(rate * 0.002))
    var chunk: [(Double, Float)] = []
    for i in stride(from: 0, to: Int(buffer.frameLength), by: block) {
        let peak = (i..<min(i + block, Int(buffer.frameLength))).map { abs(samples[$0]) }.max() ?? 0
        chunk.append((start + Double(i) / rate, peak))
    }
    lock.lock(); peaks += chunk; lock.unlock()
}
try engine.start()
Thread.sleep(forTimeInterval: 1)
lock.lock(); let level = peaks.map(\.peak).max() ?? 0; lock.unlock()
guard level > 1e-5 else { print("No microphone signal (access allowed? lid open?)"); exit(1) }

func db(_ x: Float) -> Double { 20 * log10(Double(max(x, 1e-7))) }
func measure(_ play: () -> Void) -> Double {
    Thread.sleep(forTimeInterval: 0.3)
    let t = CFAbsoluteTimeGetCurrent()
    play()
    Thread.sleep(forTimeInterval: 0.25)
    lock.lock(); let p = peaks; lock.unlock()
    let noise = p.filter { $0.time > t - 0.28 && $0.time < t - 0.03 }.map(\.peak).sorted()
    let signal = p.filter { $0.time >= t - 0.01 && $0.time < t + 0.08 }.map(\.peak).max() ?? 0
    return max(0, db(signal) - db(noise.isEmpty ? 1e-6 : noise[noise.count * 9 / 10]))
}

// Several full passes; the median per value filters out passing cars and other noise.
let passes = Int(CommandLine.arguments.drop { $0 != "--passes" }.dropFirst().first ?? "1") ?? 1
let todo = patterns.filter { !(onlyNew && result[$0.name] != nil) && (only == nil || $0.name == only) }
var runs: [String: [[Double]]] = [:]
for pass in 1...passes {
    for p in todo {
        let row = [Float(0.08), 0.18, 0.35, 0.6].map { strength -> Double in
            let r = (0..<3).map { _ in measure { p.play(strength: strength) } }.sorted()
            return r[1]
        }
        runs[p.name, default: []].append(row)
        print("Pass \(pass):", p.name, row.map { Int($0) })
    }
}
for (name, rows) in runs {
    result[name] = (0..<4).map { i in
        let v = rows.map { $0[i] }.sorted()
        return (v[v.count / 2] * 10).rounded() / 10
    }
}
try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
try JSONEncoder().encode(result).write(to: out)
