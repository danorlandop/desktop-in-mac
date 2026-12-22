# Desktop in Mac

A small menu bar app that puts your windows back where they belong when you reconnect your monitor.

## Install

You need macOS 13 or later and Apple's free Command Line Tools (`xcode-select --install`).

```bash
./scripts/install.sh
```

When macOS asks, turn on **Desktop in Mac** under System Settings → Privacy & Security → Accessibility. macOS requires this for any app that moves other apps' windows. Installing a new build asks for it again.

## Use

1. Connect your monitor and arrange your windows.
2. Choose **Save Layout** from the menu bar icon.

From then on, windows go back about 2 seconds after the monitor is reconnected, and after the Mac wakes with it connected. **Restore Now** (⌃⌥⌘R) does it on demand. The saved layout only changes when you save again.

To name a connected screen, choose **Rename Screen** in the menu. The name stays with that screen when you unplug it.

## Update

```bash
git pull && ./scripts/install.sh
```

## Limits

- Apps that aren't running are skipped, not reopened.
- After an app restarts, its windows are matched by title, then by order, so two similar windows can swap.
- Some apps refuse certain sizes or positions.
- Full-screen windows, other Spaces and desktop icons are left alone.

The layout, including window titles, is stored only on your Mac, in `~/Library/Application Support/DesktopInMac/layout.json`. The app never uses the network.

## Develop

```bash
swift test
```

`REAL_WINDOWS=1 swift test` also moves real TextEdit windows; it needs full Xcode and Accessibility permission for your terminal.
