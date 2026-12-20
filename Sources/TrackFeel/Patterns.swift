import Foundation

/// A click feel. Short pulses (< 8 ms) are crisp but audible; longer, low ones are felt more than heard.
struct Pattern {
    let name: String
    let hint: String
    private let wave: Haptics.Wave?
    private let snap: (delay: Double, wave: Haptics.Wave?)?

    init(_ name: String, _ hint: String, ms: Double, _ tones: [(String, Double, Double)],
         snap: (delay: Double, ms: Double, kHz: Double)? = nil) {
        self.name = name
        self.hint = hint
        wave = Haptics.wave(ms: ms, tones.map { (type: $0.0, kHz: $0.1, weight: $0.2) })
        self.snap = snap.map { ($0.delay, Haptics.wave(ms: $0.ms, [(type: "Sine", kHz: $0.kHz, weight: 1)])) }
    }

    /// Plays off the main thread: each pulse blocks a few milliseconds, which would delay the next click.
    func play(strength: Float) {
        guard let wave else { return }
        Pattern.queue.async { Haptics.play(wave, strength: strength) }
        if let snap, let second = snap.wave {
            Pattern.queue.asyncAfter(deadline: .now() + snap.delay / 1000) { Haptics.play(second, strength: strength) }
        }
    }
    private static let queue = DispatchQueue(label: "trackfeel.haptics", qos: .userInteractive)
}

let patterns: [Pattern] = [
    Pattern("Edgy", "like Dry with a soft core, much quieter", ms: 8, [("Square", 0.18, 1), ("Sine", 0.09, 1)]),
    Pattern("Rough", "like Dry, grainy, much quieter", ms: 8, [("Sawtooth", 0.15, 1)]),
    Pattern("Pebble", "grainy like small pebbles", ms: 8, [("Sine", 0.07, 1), ("Sine", 0.13, 0.8), ("Sine", 0.21, 0.5)]),
    Pattern("Deep", "deep rumble", ms: 18, [("Sine", 0.06, 1)]),
    Pattern("Breath", "soft, long wave", ms: 45, [("Sine", 0.09, 1)]),
    Pattern("Button", "press in, then it snaps", ms: 18, [("Sine", 0.07, 1)], snap: (delay: 32, ms: 8, kHz: 0.14)),
    Pattern("Futuristic", "floating, slightly shimmering", ms: 12, [("Sine", 0.07, 1), ("Sine", 0.11, 0.8)]),
    Pattern("Velvet", "short and velvety", ms: 20, [("Sine", 0.12, 1)]),
    Pattern("Quick", "short yet quiet", ms: 10, [("Sine", 0.12, 1)]),
    Pattern("Kick", "deep thump, bright attack", ms: 8, [("Sine", 0.05, 1), ("Sine", 0.28, 0.7)]),
    Pattern("Plop", "round like a bubble", ms: 6, [("Sine", 0.10, 1), ("Sine", 0.05, 0.7)]),
    Pattern("Crisp", "crisp, like a real click", ms: 5, [("Sine", 0.23, 1)]),
    Pattern("Dry", "hard and edgy", ms: 4, [("Square", 0.18, 1)]),
    Pattern("Rich", "full and strong", ms: 9, [("Sawtooth", 0.13, 1)]),
]


func pattern(named name: String?) -> Pattern {
    patterns.first { $0.name == name } ?? patterns.first { $0.name == "Quick" }!
}
