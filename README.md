# VibeCat 🐱🎧

A tiny animated cat wearing wired earphones that lives on your macOS desktop and vibes to whatever Spotify is playing. Work in progress — full README lands in Phase 7.

## Build & run (dev)

Requires macOS 13+, Swift toolchain (Command Line Tools are enough), and the Spotify desktop app.

```sh
scripts/build.sh          # builds build/VibeCat.app (debug)
open build/VibeCat.app    # launch
```

Watch logs:

```sh
log stream --predicate 'subsystem == "com.ryzzzen.vibecat"' --style compact
```

Quit:

```sh
pkill -x VibeCat
```

On first launch with Spotify running, macOS will ask to allow **VibeCat to control Spotify** (Automation permission) — this is the read-only AppleScript bridge used for track metadata. Approve it.
