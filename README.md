# TrackFeel

A tiny macOS menu bar app that replaces the click of the Force Touch trackpad with a **quieter, adjustable one**.

The built-in click is loud enough to annoy people around you in a classroom, library or meeting, and Apple's
"Silent clicking" only goes so far. TrackFeel turns Apple's click feedback off and plays its own haptic pulse
on every real press instead: you choose how it feels and how audible it is.

<p align="center"><img src="docs/menu.png" width="560" alt="TrackFeel menu with click strength and patterns"></p>

## Features

- **14 click patterns**, from soft waves to crisp clicks, sorted from quietest to loudest
- **Strength levels** for the normal click and for Force Click, each with its own pattern
- **Loudness hint** next to every pattern, measured with the Mac's microphone
- **Hover to preview**: move the pointer over a pattern or level to feel it
- Click on press and release, optional feedback for tap-to-click
- **Active always, only when muted, or when muted or headphones are connected** (e.g. AirPods)
- Start at login, pause with one click; quitting always restores Apple's normal haptics

## Requirements

- Mac with a Force Touch trackpad (tested on MacBook Air M3)
- macOS 14 or later, Apple silicon

## Install

1. Download `TrackFeel.zip` from the [latest release](../../releases), unzip it and move `TrackFeel.app` to Applications.
2. The app is not notarized. On first launch open **System Settings → Privacy & Security** and click **Open Anyway**.
3. Allow **Input Monitoring** when asked (needed to notice trackpad presses), then reopen TrackFeel.

The hand icon in the menu bar holds all settings.

## Build from source

```sh
./build.sh                     # ad-hoc signed app in build/TrackFeel.app
SIGN="My Identity" ./build.sh  # sign with your own certificate
```

Tip: signing every build with the same certificate keeps the Input Monitoring permission across rebuilds.

## How it works

TrackFeel uses Apple's private `MultitouchSupport` framework to switch off the system click feedback and to play
custom waveforms on the trackpad's haptic motor. A listen-only event tap tells it when a real press (or a Force Click)
happens; tap-to-click is told apart because a physical press reports a pressure stage first.

Findings from measuring with a microphone:

- The motor has a lower limit around 5 % strength; below that it does not get weaker.
- Loudness depends mostly on the pulse length: very short pulses (under about 8 ms) make an audible tick,
  longer, low pulses are felt more than heard.

`Tools/measure` re-measures how audible each pattern is (put the Mac on a table and keep quiet).
`Tools/make_icon.swift` draws the app icon.

## Caveats

- Uses private Apple APIs: a macOS update can break it, and it can never be in the Mac App Store.
- The trackpad's click pressure setting only takes effect after logging out and in again.
- External Magic Trackpads are not supported.

## License

MIT
