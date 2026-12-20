import AppKit
import AudioToolbox

/// Small helpers around macOS: audio output state, trackpad prefs, login item, measured loudness.
enum System {
    private static func outputDevice() -> AudioDeviceID? {
        var dev = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev) == noErr ? dev : nil
    }

    private static func read<T: Numeric>(_ dev: AudioDeviceID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ initial: T) -> T? {
        var value = initial, size = UInt32(MemoryLayout<T>.size)
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        let status = withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, $0) }
        return status == noErr ? value : nil
    }

    static var isMuted: Bool {
        guard let dev = outputDevice() else { return false }
        if read(dev, kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, UInt32(0)) == 1 { return true }
        let volume = read(dev, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput, Float32(1)) ?? 1
        return volume < 0.001
    }

    /// Bluetooth (AirPods), USB or wired headphones.
    static var headphonesConnected: Bool {
        guard let dev = outputDevice() else { return false }
        let transport = read(dev, kAudioDevicePropertyTransportType, kAudioObjectPropertyScopeGlobal, UInt32(0)) ?? 0
        if [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE, kAudioDeviceTransportTypeUSB].contains(transport) { return true }
        return read(dev, kAudioDevicePropertyDataSource, kAudioDevicePropertyScopeOutput, UInt32(0)) == 0x6864_706E // 'hdpn'
    }

    // Click pressure (0 light, 1 medium, 2 firm). macOS applies it after the next login.
    private static let trackpadDomains = ["com.apple.AppleMultitouchTrackpad", "com.apple.driver.AppleBluetoothMultitouch.trackpad"]
    static var clickPressure: Int {
        get { UserDefaults(suiteName: trackpadDomains[0])?.integer(forKey: "FirstClickThreshold") ?? 1 }
        set {
            for domain in trackpadDomains {
                let prefs = UserDefaults(suiteName: domain)
                prefs?.set(newValue, forKey: "FirstClickThreshold")
                prefs?.set(newValue, forKey: "SecondClickThreshold")
            }
        }
    }

    // Start at login via a LaunchAgent.
    private static let agent = URL(fileURLWithPath: NSHomeDirectory() + "/Library/LaunchAgents/io.github.trackfeel.plist")
    static var launchAtLogin: Bool {
        get { FileManager.default.fileExists(atPath: agent.path) }
        set {
            if newValue {
                let plist: NSDictionary = ["Label": "io.github.trackfeel", "RunAtLoad": true,
                                           "ProgramArguments": ["/usr/bin/open", "-a", Bundle.main.bundlePath]]
                plist.write(to: agent, atomically: true)
            } else {
                try? FileManager.default.removeItem(at: agent)
            }
        }
    }

    /// dB above room noise per pattern at strengths 8 / 18 / 35 / 60 %.
    /// Your own measurement (Tools/measure) wins over the values shipped with the app.
    static var loudness: [String: [Double]] {
        let own = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support/TrackFeel/loudness.json")
        let shipped = Bundle.main.url(forResource: "loudness", withExtension: "json")
        for url in [own, shipped].compactMap({ $0 }) {
            if let data = try? Data(contentsOf: url), let values = try? JSONDecoder().decode([String: [Double]].self, from: data) { return values }
        }
        return [:]
    }
}
