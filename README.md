# MouseSwipe

Three-finger trackpad swipes for a regular mouse on macOS.

Hold a mouse button (e.g. the side button MOUSE_5) and move the mouse:

| Mouse movement | Result |
|---|---|
| left / right | Switch Spaces — the desktop slides smoothly, following the mouse |
| up | Mission Control |
| down | App Exposé (windows of the current app) |
| plain click, no movement | Passed through unchanged (e.g. browser back/forward) |

MouseSwipe doesn't send keyboard shortcuts. It posts the same gesture events (DockSwipe) that the trackpad generates, so the animations are the native ones. When you release the button, macOS decides whether to finish the transition or snap back, based on distance and speed, just like with a trackpad.

## Requirements

- macOS (tested on macOS 26, Apple Silicon)
- Xcode Command Line Tools (`xcode-select --install`) for `swiftc`

## Installation

Run the interactive setup:

```sh
./setup.sh
```

It asks for the main options (button, sensitivity, dead zone, directions, click passthrough), then builds the app and installs it:

- the app goes to `~/Applications/MouseSwipe.app` (background app, no Dock icon)
- a LaunchAgent at `~/Library/LaunchAgents/local.mouseswipe.plist` starts it at login and restarts it if it exits
- your choices are saved to `~/.config/mouseswipe/config` and offered as defaults next time

At the end the System Settings → Privacy & Security → **Accessibility** pane opens. Turn on **MouseSwipe**. If it's not listed, add it with **+** (press Cmd+Shift+G and enter `~/Applications/MouseSwipe.app`). The program picks up the permission on its own within a few seconds.

> Every reinstall produces a new (ad-hoc) code signature, so the installer resets the old Accessibility entry and you need to turn the switch on again.

To skip the questions, pass options straight to the installer:

```sh
./install.sh --button 4 --distance 400 --invert
```

## Options

| Option | Default | Description |
|---|---|---|
| `-b, --button N` | `5` | Trigger button: 5 = MOUSE_5, 4 = MOUSE_4, 3 = middle |
| `-d, --distance PX` | `500` | Mouse movement equal to one full Space (lower = more sensitive) |
| `--deadzone PX` | `6` | Movement before the gesture starts and its axis locks |
| `--invert` | off | Invert horizontal direction |
| `--invert-vertical` | off | Invert vertical direction |
| `--no-vertical` | off | Disable up/down gestures |
| `--no-passthrough` | off | Don't pass through a plain click of the trigger button |
| `-v, --verbose` | off | Log events |
| `--selftest` | — | Swipe one Space over and back, then report whether it worked |

## Running without installing

```sh
./build.sh
build/MouseSwipe.app/Contents/MacOS/MouseSwipe --verbose
```

When run from a terminal, the terminal app (Terminal, iTerm, …) needs the Accessibility permission instead. Restart the terminal after granting it.

## Troubleshooting

- **Log:** `/tmp/mouseswipe.log`
- **Restart:** `launchctl kickstart -k gui/$(id -u)/local.mouseswipe`
- **Nothing happens:** check that MouseSwipe is enabled under Accessibility. macOS doesn't apply a new permission to a running process; MouseSwipe exits and relaunches on its own, or you can use the restart command above.
- **Conflicts:** other mouse tools (Mac Mouse Fix, BetterTouchTool, …) that also capture the same button may interfere. Unbind the button there or pick another one with `--button`.
- **Stopped working after a macOS update:** the gesture event format is private and undocumented, so Apple may change it.

## Uninstall

```sh
./uninstall.sh
```

## How it works

A `CGEventTap` intercepts the trigger button. While it's held, the cursor is frozen (`CGAssociateMouseAndMouseCursorPosition`) and the mouse deltas are turned into a DockSwipe gesture: a pair of private `CGEvent`s (types 29 and 30) carrying the phase (began/changed/ended), the accumulated offset and the exit speed. The field layout is based on the work of the [Mac Mouse Fix](https://github.com/noah-nuebling/mac-mouse-fix) project.

## Project layout

```
Sources/main.swift   the program
build.sh             builds build/MouseSwipe.app (ad-hoc signed)
setup.sh             interactive setup → install.sh
install.sh           installs the app + LaunchAgent
uninstall.sh         removes everything
```
