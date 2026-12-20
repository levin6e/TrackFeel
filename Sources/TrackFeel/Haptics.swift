import Foundation

/// Thin wrapper around Apple's private MultitouchSupport framework (Force Touch actuator).
enum Haptics {
    typealias Wave = UnsafeMutableRawPointer

    private static let lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    private static func fn<T>(_ name: String, _: T.Type) -> T { unsafeBitCast(dlsym(lib, name)!, to: T.self) }

    private static let actuator: UnsafeMutableRawPointer = {
        let device = fn("MTDeviceCreateDefault", (@convention(c) () -> UnsafeMutableRawPointer?).self)()!
        let act = fn("MTDeviceGetMTActuator", (@convention(c) (UnsafeMutableRawPointer) -> UnsafeMutableRawPointer?).self)(device)!
        _ = fn("MTActuatorOpen", (@convention(c) (UnsafeMutableRawPointer) -> Int32).self)(act)
        return act
    }()
    private static let getSystem = fn("MTActuatorGetSystemActuationsEnabled", (@convention(c) (UnsafeMutableRawPointer) -> Bool).self)
    private static let setSystem = fn("MTActuatorSetSystemActuationsEnabled", (@convention(c) (UnsafeMutableRawPointer, Bool) -> Int32).self)
    private static let create = fn("MTActuationCreateFromDictionary", (@convention(c) (CFDictionary, Int32) -> Wave?).self)
    private static let actuate = fn("MTActuationActuate", (@convention(c) (Wave, UnsafeMutableRawPointer, UInt32, Float, Float) -> Int32).self)

    /// Apple's own click feedback.
    static var systemClicks: Bool {
        get { getSystem(actuator) }
        set { _ = setSystem(actuator, newValue) }
    }

    /// Gaussian pulse of `ms` milliseconds made of tones (Sine, Square or Sawtooth; frequency in kHz).
    static func wave(ms: Double, _ tones: [(type: String, kHz: Double, weight: Double)]) -> Wave? {
        let total = tones.reduce(0) { $0 + $1.weight }
        let dict: [String: Any] = [
            "BaseWaveform": ["Type": "Gaussian", "Amplitude": 1.0, "DurationMS": ms],
            "Tones": tones.map { ["Type": $0.type, "Amplitude": $0.weight / total, "DurationMS": ms, "DelayMS": 0.0, "FrequencykHz": $0.kHz] },
        ]
        return create(dict as CFDictionary, 0)
    }

    static func play(_ wave: Wave, strength: Float) { _ = actuate(wave, actuator, 0, strength, 0) }
}
