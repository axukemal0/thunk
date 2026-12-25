# Thunk

Control your Mac by knocking on it. Thunk uses the MacBook's built-in motion sensors to tell where you knocked: the left or right side of the screen, or left or right of the trackpad. Each place can have its own action for a single, double and triple knock.

![Thunk](docs/thunk.png)

## Install

1. [Download Thunk.dmg](../../releases/latest/download/Thunk.dmg) and open it.
2. Drag Thunk to Applications and open it.
3. If macOS blocks the first launch, go to System Settings > Privacy & Security and click **Open Anyway**. The app is not notarized by Apple.
4. Follow the setup window: allow access, then teach the four zones.

If permission stops working after an update, remove Thunk from System Settings > Privacy & Security > Accessibility and add it again.

## Requirements

- An Apple silicon MacBook with a motion sensor (tested on an M5 MacBook Pro)
- macOS 26 or later

## What it does

- Mute sound or microphone, play, pause and change tracks
- Take screenshots, lock the screen, open apps and web pages
- Press keyboard shortcuts, run Shortcuts and terminal commands
- Play emoji effects that start where you knocked, even over full-screen apps
- Keep separate profiles, each with its own actions and taught knocks
- Learn from corrections: click "Wrong place?" and show where you really knocked

![Effects](docs/effects.png)

## Privacy

Thunk never connects to the internet. To stay quiet while you type, it notices that a key was pressed, not which one. A small log of knocks and actions stays on your Mac in `~/Library/Logs/Thunk`.

## Build from source

```sh
./build.sh
swift test
```
