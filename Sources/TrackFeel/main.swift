import AppKit

// TrackFeel: replaces the Force Touch click with a quieter, adjustable one.

let clickStrengths: [Float] = [0, 0.012, 0.025, 0.08, 0.18, 0.35]   // Aus, Stufe 1-5
let forceStrengths: [Float] = [0, 0.08, 0.18, 0.35, 0.6]            // Aus, Stufe 1-4
let measuredStrengths: [Float] = [0.08, 0.18, 0.35, 0.6]            // columns of loudness.json

let faq: [(String, String)] = [
    ("Why can I still hear the quietest option?",
     "The haptic motor has a lower limit at about 5 % strength and does not get weaker below that. The click only gets quieter through the pattern: soft, longer patterns like Breath, Velvet or Quick are barely audible, short hard ones like Crisp or Dry tick audibly."),
    ("Why do the lowest levels feel the same?",
     "Because of the same lower limit: macOS raises very weak pulses to a minimum. Noticeable differences only start at the higher levels."),
    ("Why are short patterns louder than long ones?",
     "A very short pulse (under 8 ms) makes the glass surface vibrate hard and tick. Longer, soft waves are felt but hardly heard."),
    ("What does the loudness in brackets mean?",
     "It was measured with the microphone, on a table, relative to room noise. It shows how well others hear the click, not how strongly you feel it."),
    ("Why does TrackFeel need Input Monitoring?",
     "To notice when you press the trackpad. TrackFeel only reads clicks and pressure stages, no keystrokes, and stores or sends nothing."),
    ("Why does it sometimes click like before for a moment?",
     "After sleep or changes in System Settings, macOS turns Apple's haptics back on. TrackFeel switches them off again within 3 seconds."),
    ("Why doesn't the click pressure apply right away?",
     "macOS only applies the click pressure after logging out and in again when it is not set in System Settings."),
    ("Why does the menu open late when tapping with two fingers?",
     "macOS does that itself, also without TrackFeel: on a two-finger tap it waits briefly to see whether you want to scroll. A two-finger press is a right click right away. TrackFeel only listens and cannot delay clicks."),
    ("Is TrackFeel safe, and what happens when I quit?",
     "TrackFeel uses an internal Apple interface and changes nothing permanently. When you quit or pause, Apple's normal haptics are back immediately. A macOS update could break TrackFeel, though."),
]

final class Settings {
    private let d = UserDefaults.standard
    init() {
        d.register(defaults: ["enabled": true, "mode": 0, "clickLevel": 2, "forceLevel": 2, "pattern": "Quick",
                              "forcePattern": "Quick", "onRelease": true, "onTap": false])
    }
    var enabled: Bool { get { d.bool(forKey: "enabled") } set { d.set(newValue, forKey: "enabled") } }
    var mode: Int { get { d.integer(forKey: "mode") } set { d.set(newValue, forKey: "mode") } }   // 0 always, 1 muted, 2 muted or headphones
    var clickLevel: Int { get { d.integer(forKey: "clickLevel") } set { d.set(newValue, forKey: "clickLevel") } }
    var forceLevel: Int { get { d.integer(forKey: "forceLevel") } set { d.set(newValue, forKey: "forceLevel") } }
    var pattern: String { get { d.string(forKey: "pattern")! } set { d.set(newValue, forKey: "pattern") } }
    var forcePattern: String { get { d.string(forKey: "forcePattern")! } set { d.set(newValue, forKey: "forcePattern") } }
    var onRelease: Bool { get { d.bool(forKey: "onRelease") } set { d.set(newValue, forKey: "onRelease") } }
    var onTap: Bool { get { d.bool(forKey: "onTap") } set { d.set(newValue, forKey: "onTap") } }
}

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let s = Settings()
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var tap: CFMachPort?
    var stage = 0, wasForce = false, downPlayed = false, physical = false
    var pendingDown: Date?   // press without pressure info yet (right clicks report it just after)
    var lastPress = Date.distantPast
    var wasActive: Bool?

    var active: Bool {
        guard s.enabled else { return false }
        switch s.mode {
        case 1: return System.isMuted
        case 2: return System.isMuted || System.headphonesConnected
        default: return true
        }
    }

    // MARK: Haptics

    func click(force: Bool = false) {
        let strength = force ? forceStrengths[s.forceLevel] : clickStrengths[s.clickLevel]
        if strength > 0 { pattern(named: force ? s.forcePattern : s.pattern).play(strength: strength) }
    }

    func handle(_ e: NSEvent) {
        guard active else { return }
        switch e.type {
        case .leftMouseDown, .rightMouseDown:
            // A real press reports pressure stage 1 just before; tap-to-click does not.
            physical = Date().timeIntervalSince(lastPress) < 0.15
            downPlayed = physical || s.onTap
            stage = 1; wasForce = false
            pendingDown = physical ? nil : Date()
            if downPlayed { click() }
        case .leftMouseUp, .rightMouseUp:
            if s.onRelease && downPlayed && physical && !wasForce { click() }
            stage = 0; pendingDown = nil
        case .pressure:
            if e.stage >= 1 { lastPress = Date() }
            if e.stage >= 1, let t = pendingDown, Date().timeIntervalSince(t) < 0.1 {
                pendingDown = nil; physical = true
                if !downPlayed { downPlayed = true; click() }
            }
            guard stage > 0 else { return }
            if e.stage >= 2 && stage < 2 { wasForce = true; click(force: true) }
            if e.stage == 1 && stage >= 2 && s.onRelease { click(force: true) }
            if e.stage > 0 { stage = e.stage }
        default: break
        }
    }

    func applyState() {
        let a = active
        wasActive = a
        Haptics.systemClicks = !a
        statusItem.button?.appearsDisabled = !a
    }

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ n: Notification) {
        if !CGPreflightListenEventAccess() { CGRequestListenEventAccess() }
        statusItem.button?.image = NSImage(systemSymbolName: "hand.tap", accessibilityDescription: "TrackFeel")
        statusItem.menu = NSMenu()
        statusItem.menu?.delegate = self
        applyState()
        startEventTap()
        // macOS re-enables its own haptics after sleep or settings changes; also follow mute/headphones.
        let timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.active != self.wasActive { self.applyState() } else if self.active && Haptics.systemClicks { Haptics.systemClicks = false }
        }
        timer.tolerance = 2   // lets macOS batch wake-ups to save battery
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.applyState()
        }
    }

    func applicationWillTerminate(_ n: Notification) { Haptics.systemClicks = true }

    func startEventTap() {
        // Left and right (two-finger) clicks plus gesture events (type 29), which carry the Force Touch pressure stage.
        let clicks: [CGEventType] = [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp]
        let mask = clicks.reduce(CGEventMask(1 << 29)) { $0 | 1 << $1.rawValue }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly, eventsOfInterest: mask,
                                callback: { _, type, event, ref in
                                    let app = Unmanaged<App>.fromOpaque(ref!).takeUnretainedValue()
                                    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                                        if let tap = app.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                                    } else if let e = NSEvent(cgEvent: event), [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .pressure].contains(e.type) {
                                        app.handle(e)
                                    }
                                    return Unmanaged.passUnretained(event)
                                }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    // MARK: Menu

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        // Hovering an entry plays it as a preview.
        if let p = item?.representedObject as? (String, Float) { pattern(named: p.0).play(strength: p.1) }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem.menu else { return }
        menu.removeAllItems()
        let loud = System.loudness

        // dB at the measured strength closest to `strength`.
        func label(_ name: String, _ strength: Float) -> String {
            guard strength > 0, let values = loud[name], values.count == 4 else { return "" }
            let i = measuredStrengths.lastIndex { $0 <= strength } ?? 0
            let db = values[i]
            return "(" + (db < 35 ? "quiet" : db < 42 ? "louder" : db < 50 ? "medium" : "loud") + ")"
        }

        func entry(_ title: String, _ action: Selector?, tag: Int = 0, on: Bool = false, hint: String = "",
                   preview: (String, Float)? = nil, in m: NSMenu) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self; item.tag = tag; item.state = on ? .on : .off
            item.isEnabled = action != nil
            item.representedObject = preview
            if !hint.isEmpty {
                let t = NSMutableAttributedString(string: title, attributes: [.font: NSFont.menuFont(ofSize: 0)])
                t.append(NSAttributedString(string: "  " + hint, attributes: [.font: NSFont.menuFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]))
                item.attributedTitle = t
            }
            m.addItem(item)
        }
        func submenu(_ title: String, _ symbol: String, _ detail: String, in m: NSMenu, _ fill: (NSMenu) -> Void) {
            let sub = NSMenu(); sub.delegate = self; fill(sub)
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.submenu = sub
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            let t = NSMutableAttributedString(string: title, attributes: [.font: NSFont.menuFont(ofSize: 0)])
            t.append(NSAttributedString(string: "   " + detail, attributes: [.font: NSFont.menuFont(ofSize: 0), .foregroundColor: NSColor.secondaryLabelColor]))
            item.attributedTitle = t
            m.addItem(item)
        }
        func levelName(_ i: Int) -> String { i == 0 ? "Off" : "Level" + " \(i)" }

        func strengthItems(_ m: NSMenu, strengths: [Float], current: Int, patternName: String, action: Selector) {
            entry("Strength", nil, in: m)
            for (i, st) in strengths.enumerated() {
                entry(levelName(i), action, tag: i, on: current == i, hint: label(patternName, st),
                      preview: i == 0 ? nil : (patternName, st), in: m)
            }
        }
        func patternItems(_ m: NSMenu, current: String, strength: Float, action: Selector) {
            let ref = max(strength, measuredStrengths[1])
            // quietest first, at the strength currently set
            let col = measuredStrengths.lastIndex { $0 <= strength } ?? 0
            let list = patterns.sorted { (loud[$0.name]?[col] ?? 0) < (loud[$1.name]?[col] ?? 0) }
            func add(_ p: Pattern, _ to: NSMenu) {
                entry(p.name, action, tag: patterns.firstIndex { $0.name == p.name }!, on: p.name == current,
                      hint: [p.hint, label(p.name, strength)].filter { !$0.isEmpty }.joined(separator: " "),
                      preview: (p.name, ref), in: to)
            }
            list.forEach { add($0, m) }
        }

        let modes = ["Always", "Only when muted", "When muted or headphones"]
        submenu("Manage", "gearshape", s.enabled ? (active ? "Active" : "Waiting") : "Paused", in: menu) { m in
            entry(s.enabled ? "Pause" : "Resume", #selector(toggleEnabled), in: m)
            m.addItem(.separator())
            submenu("Active", "clock", modes[s.mode], in: m) { am in
                for (i, t) in modes.enumerated() { entry(t, #selector(setMode(_:)), tag: i, on: s.mode == i, in: am) }
            }
            submenu("Help", "info.circle", "", in: m) { im in
                for (i, q) in faq.enumerated() { entry(q.0, #selector(showFAQ(_:)), tag: i, in: im) }
            }
            entry("About TrackFeel", #selector(about), in: m)
            entry("Start at login", #selector(toggleLogin), on: System.launchAtLogin, in: m)
            m.addItem(.separator())
            entry("Quit TrackFeel", #selector(quit), in: m)
        }
        if !CGPreflightListenEventAccess() || tap == nil { entry("Input Monitoring missing", nil, in: menu) }
        menu.addItem(.separator())

        submenu("Click", "cursorarrow.click", s.clickLevel == 0 ? "Off" : "\(levelName(s.clickLevel)) · \(pattern(named: s.pattern).name)", in: menu) { m in
            strengthItems(m, strengths: clickStrengths, current: s.clickLevel, patternName: s.pattern, action: #selector(setClickLevel(_:)))
            m.addItem(.separator())
            submenu("Pattern", "waveform", pattern(named: s.pattern).name, in: m) { pm in
                patternItems(pm, current: s.pattern, strength: clickStrengths[s.clickLevel], action: #selector(setPattern(_:)))
            }
            m.addItem(.separator())
            entry("Also on release", #selector(toggleRelease), on: s.onRelease, in: m)
            entry("Also on tap", #selector(toggleTap), on: s.onTap, in: m)
        }
        submenu("Force Click", "hand.point.up.braille", s.forceLevel == 0 ? "Off" : "\(levelName(s.forceLevel)) · \(pattern(named: s.forcePattern).name)", in: menu) { m in
            strengthItems(m, strengths: forceStrengths, current: s.forceLevel, patternName: s.forcePattern, action: #selector(setForceLevel(_:)))
            m.addItem(.separator())
            submenu("Pattern", "waveform", pattern(named: s.forcePattern).name, in: m) { pm in
                patternItems(pm, current: s.forcePattern, strength: forceStrengths[s.forceLevel], action: #selector(setForcePattern(_:)))
            }
        }
        let pressures = ["Light", "Medium", "Firm"]
        submenu("Click pressure", "hand.tap", pressures[min(max(System.clickPressure, 0), 2)], in: menu) { m in
            entry("How firmly you press", nil, in: m)
            entry("Applies after logging out and in", nil, in: m)
            for (i, t) in pressures.enumerated() { entry(t, #selector(setPressure(_:)), tag: i, on: System.clickPressure == i, in: m) }
        }
    }

    // MARK: Actions

    @objc func toggleEnabled() { s.enabled.toggle(); applyState() }
    @objc func setMode(_ i: NSMenuItem) { s.mode = i.tag; applyState() }
    @objc func setClickLevel(_ i: NSMenuItem) { s.clickLevel = i.tag }
    @objc func setForceLevel(_ i: NSMenuItem) { s.forceLevel = i.tag }
    @objc func setPattern(_ i: NSMenuItem) { s.pattern = patterns[i.tag].name; s.forcePattern = s.pattern }   // force follows, can be changed after
    @objc func setForcePattern(_ i: NSMenuItem) { s.forcePattern = patterns[i.tag].name }
    @objc func toggleRelease() { s.onRelease.toggle() }
    @objc func toggleTap() { s.onTap.toggle() }
    @objc func setPressure(_ i: NSMenuItem) { System.clickPressure = i.tag }
    @objc func toggleLogin() { System.launchAtLogin.toggle() }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: NSAttributedString(
            string: "A quieter, adjustable click for the Force Touch trackpad.\n\nMIT License · by Levin",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])])
    }
    @objc func showFAQ(_ i: NSMenuItem) {
        let alert = NSAlert()
        alert.messageText = faq[i.tag].0
        alert.informativeText = faq[i.tag].1
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

// Always give the normal haptics back, however the app ends.
for sig in [SIGINT, SIGTERM, SIGHUP] { signal(sig) { _ in Haptics.systemClicks = true; exit(0) } }
let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
