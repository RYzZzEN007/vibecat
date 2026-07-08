# VibeCat 🐱🎧

A tiny animated cat wearing wired earphones that lives on your macOS desktop and reacts to whatever the Spotify desktop app is doing:

- **Spotify closed / stopped** → curls up and sleeps (rendering fully pauses — ~0% CPU).
- **Music paused** → sits idle: blinks, flicks its tail, occasionally licks a paw.
- **Music playing** → vibes. Head-bobs land on the *actual beat* — VibeCat captures Spotify's audio (only Spotify's) and runs real onset detection, no BPM-metadata guessing. The dangling earphone cable swings with the motion (small verlet rope simulation).
- **Energy-adaptive**: quiet lo-fi gets a slow half-lidded sway; high-energy tracks get full-body bounce with ear flicks. Intensity crossfades smoothly between chill / groove / hype.
- **Track change** → ears perk up. Skip 3 tracks in 10 seconds → dizzy × eyes.
- **Album-art theming** → the dominant color of the current cover tints the earphone cable and a soft glow behind the cat.
- **Petting** → hover for an ear wiggle, click for a happy squint and purr wiggle. Drag the cat anywhere; it squashes and stretches on landing and remembers its spot per display.

Three characters are included: **Sprite Cat** (default — an artist-made 64×64 pixel-art sprite pack with 66 animations, black/ginger/white fur variants, pixel headphones tinted by album art, and beat-synced music-note particles), plus two fully code-drawn cats (Pixel Black Cat and Earphone Cat) that build with zero assets.

### Sprite pack (not included in the repo)

The sprite sheets live in `assets/catpack/PACK/` and are **not committed** (no
redistribution license was found in the pack). Supply your own copy of the
pack — the loader expects `cat 1/2/3 (64х64).png` sheets (14×72 grid of 64px
frames; see [docs/animation-map.json](docs/animation-map.json) for the layout)
— or use the code-drawn characters, which need nothing.

> **Credits**: cat sprite pack by _[pack author — fill in name/URL]_. All
> rights remain with the original artist.

## Requirements

- macOS 13+ (built and tested on macOS 26)
- Swift toolchain — Xcode Command Line Tools are enough (`xcode-select --install`)
- Spotify desktop app

## Build & run

```sh
scripts/build.sh release      # → build/VibeCat.app (ad-hoc signed)
open build/VibeCat.app
```

To keep it around, copy it to Applications:

```sh
cp -R build/VibeCat.app /Applications/
```

VibeCat is a menu-bar app (no Dock icon). Look for the little cat-head glyph in the menu bar: now-playing line, hide/show, always-on-top, reset position, launch at login, quit.

## Companion mode

Beyond music, the cat keeps you company:

- **Input reactions** — faces your cursor while idle; sustained typing with no music makes it knead its paws at your typing speed; burst typing triggers a comic overheat; playing the cursor near the cat provokes a pounce (rate-limited); dragging it gives mochi stretch + shake wobble + jelly landing.
- **Peek mode** — when the frontmost app goes fullscreen (video etc.), the cat slides off-screen leaving just ears and eyes peeking; returns when fullscreen ends.
- **Care** — greets you by name on launch and first activity of the day; stretch reminders after N minutes of continuous activity (default 45, click the cat to snooze); "Set Reminder…" delivers your note at the chosen time with a hop and a speech bubble; naps after 5 idle minutes with no music.
- **Pomodoro** — start/stop from the menu bar (default 25/5, configurable); a tiny timer chip floats beside the cat, which looks focused during work blocks and celebrates breaks.
- **Agent watch (experimental)** — notices running `claude` CLI processes; the cat "thinks along" while an agent works and does a happy jump with a "done!" bubble when a substantial session finishes.

Every feature has a menu-bar toggle, persisted in UserDefaults.

### Permissions it will ask for

| Dialog | Why | When |
|---|---|---|
| **Automation → Spotify** | Read-only AppleScript queries for track metadata and artwork URL. VibeCat never controls playback. | First launch with Spotify running |
| **Screen & System Audio Recording** | ScreenCaptureKit per-app *audio* capture of Spotify — this is what beat detection listens to. Nothing is recorded or stored; samples are analyzed and discarded in real time. | First time music plays |
| **Accessibility** | The typing-reaction monitor counts keystrokes **per second and nothing else** — key identity is never read, inspected, logged, or stored (the handler is a bare counter increment; see `InputMonitor.swift`). Deny it and everything except typing reactions still works. | First launch with input reactions enabled |

If you decline the audio permission the cat still works (sleep/idle/play states, theming, petting) — it just vibes without beat-accurate motion. Grant it later under System Settings → Privacy & Security → Screen & System Audio Recording, then relaunch.

### Dev workflow

```sh
scripts/build.sh                        # debug build
build/VibeCat.app/Contents/MacOS/VibeCat --render-preview /tmp/previews
                                        # render idle/sleeping/vibing PNGs
/usr/bin/log stream --predicate 'subsystem == "com.ryzzzen.vibecat"' --style compact
                                        # watch logs (state changes, BPM estimates)
```

## How it works

```
PlaybackMonitor ──(distributed notifications + AppleScript)──▶ playback state, track
AudioAnalyzer ───(ScreenCaptureKit audio tap → vDSP FFT)─────▶ onBeat(strength), energy 0…1
ArtworkThemer ───(artwork URL → dominant color, cached)──────▶ accent color
                              │
                              ▼
                       CharacterEngine ──▶ Character (protocol)
                              │                  ▲
                              ▼                  │
                    OverlayWindowController   EarphoneCat
                    (transparent SKView,      (the cat, drawn
                     click-through mgmt)       entirely in code)
```

- **Playback detection** listens for `com.spotify.client.PlaybackStateChanged` (no polling) and falls back to one-shot AppleScript queries at startup/wake.
- **Beat detection**: 1024-point Hann-windowed FFT every 512 samples; spectral flux + bass-weighted flux feed an adaptive mean+1.5σ threshold with a 280 ms refractory period. RMS loudness blended with spectral centroid gives the smoothed energy value.
- **Performance**: the SpriteKit scene pauses entirely while sleeping or occluded, runs 12 fps idle, 60 fps only while vibing. Audio capture is suspended whenever Spotify isn't playing. The cable simulation auto-sleeps once settled.

## Make your own character

The engine doesn't know it's driving a cat. Implement `Character` (see
[Character.swift](Sources/VibeCat/Character/Character.swift)) and swap it in at the
`EarphoneCat()` construction site in [AppDelegate.swift](Sources/VibeCat/AppDelegate.swift):

```swift
import SpriteKit

final class DiscoBlob: SKNode, Character {
    var node: SKNode { self }
    let hitBounds = CGRect(x: -50, y: -50, width: 100, height: 100)
    var preferredFPS: Int { 30 }

    private let blob = SKShapeNode(circleOfRadius: 50)

    override init() {
        super.init()
        blob.fillColor = .systemPurple
        addChild(blob)
    }
    required init?(coder: NSCoder) { fatalError() }

    func setState(_ state: CharacterState, animated: Bool) {
        // sleeping / idle / vibing(energy:) — pose yourself accordingly
    }
    func onBeat(strength: Float) {
        blob.run(.sequence([.scale(to: 1.15, duration: 0.05),
                            .scale(to: 1.0, duration: 0.2)]))
    }
    func onTrackChange() {}
    func onPet(_ gesture: PetGesture) {}
    func onSkipSpam() {}
    func onDropped() {}
    func setAccentColor(_ color: NSColor) { blob.fillColor = color }
    func update(deltaTime: TimeInterval, currentTime: TimeInterval) {}
}
```

The contract:

- `setState` is called on playback transitions; repeated `.vibing(energy:)` calls are live energy updates (~20 Hz).
- `onBeat` fires on detected onsets with a 0…1 strength.
- `preferredFPS` lets the engine throttle rendering per state — return low numbers when calm.
- `hitBounds` (in your root node's coordinates) defines where the character is clickable/pettable.

## Screenshots / GIF

Run `--render-preview` (above) for stills, or record the real thing:
QuickTime Player → File → New Screen Recording → drag a selection around the cat while music plays.

## License

Do whatever you like with it. Attribution appreciated.
