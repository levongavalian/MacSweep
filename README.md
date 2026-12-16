<p align="center"><img src="docs/icon.png" width="128" alt=""></p>
<h1 align="center">MacSweep</h1>
<p align="center">See what's filling your Mac, then sweep it away.</p>

![Scan results: a planet of dust whose colored bands show what is using space](docs/results.png)

The planet is the chart. Each colored band covers as much of its surface as that category takes up on your disk.

## What it finds

| Category | Where it looks | Selected for you |
| --- | --- | --- |
| User Caches | `~/Library/Caches` | Yes, except Apple's own |
| Logs | `~/Library/Logs` | Yes |
| Xcode Junk | DerivedData, device support, simulator caches | Yes |
| Developer Caches | npm, Gradle, pnpm, CocoaPods, `~/.cache` | Yes, except `~/.cache` |
| Old Downloads | `~/Downloads`, unchanged for 90 days | No |
| Large Files | Files over 500 MB in your home folder, outside `~/Library` | No |
| Trash | `~/.Trash` | Only when you open it |

![User Caches: a treemap where bigger tiles use more space](docs/category.png)

## How it stays safe

- Scanning only reads. Nothing changes until you confirm.
- Cleaning moves items to the Trash, so you can put them back.
- Emptying the Trash is the only permanent action, and it asks first.
- It never asks for your password and never goes online.

## Install

[Download MacSweep.dmg](https://github.com/levongavalian/MacSweep/releases/latest/download/MacSweep.dmg), open it and drag MacSweep into Applications. It needs macOS 14 or later and runs on Apple silicon and Intel.

The app isn't notarized by Apple, so macOS blocks it the first time. Open it once, then go to **System Settings → Privacy & Security** and choose **Open Anyway**.

To include the Trash in scans, turn on MacSweep under **Privacy & Security → Full Disk Access**.

## Build it yourself

You need Xcode. This creates the app and the DMG in `dist/`:

```bash
./build.sh
```

To try it without touching your own files, point it at any other folder laid out like a home folder:

```bash
open --env MACSWEEP_HOME=/path/to/test-home dist/MacSweep.app
```
