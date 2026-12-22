<p align="center">
  <img src="docs/icon.png" width="120" alt="Ytype icon">
</p>

<h1 align="center">Ytype</h1>

<p align="center">
  <b>Why type?</b> Tap a key, say it, and it's typed, in any app.<br>
  On-device dictation for macOS. No cloud, no account, no subscription.
</p>

<p align="center">
  <img src="docs/hero.png" width="360" alt="Ytype setup window">
  &nbsp;&nbsp;
  <img src="docs/pill.png" width="260" alt="The dictation pill">
</p>

## Why it exists

Good dictation tools send your voice to someone's server and charge monthly for it. Ytype runs NVIDIA's Parakeet speech model on your Mac's Neural Engine instead. Audio never leaves the machine, it works offline, and a ten second dictation transcribes in roughly a fifth of a second.

## The flow

1. **Tap Right ⌥** in any app. A small glass pill appears at the bottom of the screen with a live waveform.
2. **Speak.** Tap again to stop, or hold the key for push-to-talk. **Esc** cancels.
3. **The text appears** at your cursor, with punctuation and capitalisation, and your clipboard is put back as it was.

## Features

- **Parakeet-TDT 0.6B v2** on the Neural Engine via CoreML. Fast, accurate English, with punctuation.
- **Works anywhere you can type.** Text is pasted into the focused app, then your clipboard is restored.
- **Quiet-mic boost.** Low input levels are normalised before transcription, so a distant or low-gain mic still works.
- **Apple fallback.** macOS's own speech engine covers you while the model downloads on first launch.
- **Guided setup.** A first-run window walks through Microphone, Accessibility and the model download, with live progress.
- **Always on, always light.** Menu-bar only, launches at login, roughly 50 MB idle.
- **Private by construction.** No network code except the one-time model download.

## Install

With Homebrew:

```bash
brew install --cask rishabhpandyacom/tap/ytype
```

Or with one line:

```bash
curl -fsSL https://raw.githubusercontent.com/RishabhPandyacom/ytype/main/scripts/install.sh | bash
```

Or by hand:

Download the latest `Ytype-1.0.0.dmg`, drag **Ytype** to Applications and open it.

Ytype is ad-hoc signed rather than notarised, so macOS will ask you to confirm the first launch: right-click the app, choose **Open**, then **Open** again. Or, from a terminal:

```bash
xattr -dr com.apple.quarantine /Applications/Ytype.app
```

Requires an Apple Silicon Mac on macOS 26 (Tahoe) or later.

## Shortcuts

| Action | How |
|---|---|
| Start / stop dictating | Tap **Right ⌥** |
| Push-to-talk | Hold **Right ⌥**, release to finish |
| Cancel | **Esc** while recording |

The menu-bar icon has toggles for launch at login, sound effects and a trailing space, plus a **Setup…** item that reopens the checklist.

## Build from source

```bash
git clone <repo-url> && cd Ytype
./scripts/build.sh --dmg      # builds build/Ytype.app and build/Ytype-1.0.0.dmg
```

Only the Swift toolchain from Command Line Tools is needed, not Xcode. The ad-hoc signature uses a requirement based on the bundle identifier, so your Microphone and Accessibility grants survive rebuilds.

A debug build includes a self-test that synthesises speech with the system voice and pushes it through the real Parakeet pipeline at normal and very low input levels:

```bash
swift build && .build/debug/Ytype --selftest
```

## Architecture

```
Sources/Ytype/
├── App/         menu-bar app, onboarding, launch at login
├── Dictation/   session controller, Parakeet and Apple engines, hotkey, text insertion
├── UI/          dictation pill, setup window
└── Support/     design tokens, logging, debug self-test and snapshots
```

- **Capture:** `AVAudioEngine` taps the microphone and converts to 16 kHz mono as buffers arrive.
- **Transcribe:** audio is collected for the session and transcribed in a single pass on stop, which the model is fast enough to make feel instant.
- **Insert:** the text is placed on the clipboard, ⌘V is synthesised, and the previous clipboard is restored.
- **Hotkey:** a global monitor on the Right Option key, which needs Accessibility.

## Credits

Speech recognition is [NVIDIA Parakeet-TDT 0.6B v2](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v2) (CC-BY-4.0), run locally through [FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache-2.0).

## License

MIT. See [LICENSE](LICENSE). Made by Rishabh Pandya.
