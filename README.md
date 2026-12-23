<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/icon-dark.png">
    <img src="assets/icon.png" width="128" alt="Y1 Sync icon: Groove Puff, a cloud with eyes and a music note">
  </picture>
</p>

<h1 align="center">Y1 Sync</h1>

<p align="center">
  Keep your music library on an <b>Innioasis Y1</b> in order, from your Mac.<br>
  Copies only what is missing, shows every change before it happens, and clean-ups can be undone.
</p>

<p align="center">
  <a href="https://ko-fi.com/nerrosha"><img alt="Support on Ko-fi" src="https://img.shields.io/badge/Support-Ko--fi-FF5E5B?style=flat-square&logo=ko-fi&logoColor=white"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-black?style=flat-square">
  <img alt="Windows 10/11 beta" src="https://img.shields.io/badge/Windows-10%2F11%20beta%20(untested)-0078D4?style=flat-square">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-orange?style=flat-square">
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue?style=flat-square">
  <img alt="No dependencies" src="https://img.shields.io/badge/dependencies-none-brightgreen?style=flat-square">
</p>

---

The Y1 shows your music from the files and tags on its card, so a card that has grown
over time turns into a mess: the same album split in two, an artist spelled two ways,
songs the player never lists, cut-off files that will not play, hundreds of megabytes
of duplicates. **Y1 Sync** is a native Mac app (and a command-line tool) that syncs a
library to the player and cleans up what is already there.

> **Note:** the screenshots and the 4-tab layout below are from the `feat/groove-puff-redesign` branch. The latest published release, [v1.0.0](https://github.com/nerrosha/y1-sync/releases/tag/v1.0.0), still has the earlier layout.

## Screenshots

<table>
  <tr>
    <td width="50%"><img src="assets/screenshots/sync.png" alt="Sync tab: the review of what will be copied, album by album"></td>
    <td width="50%"><img src="assets/screenshots/listening.png" alt="Listening tab: what you play, from the player's own log"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Sync</b>: see what will change, album by album, before anything is written</sub></td>
    <td align="center"><sub><b>Listening</b>: what you really play, from the player's own log</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="assets/screenshots/player.png" alt="Player tab: tidy the card and check broken files"></td>
    <td width="50%"><img src="assets/screenshots/settings.png" alt="Settings tab: sync defaults"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Player</b>: tidy the card, fix broken files, clean up duplicates</sub></td>
    <td align="center"><sub><b>Settings</b>: sync defaults, player options and updates</sub></td>
  </tr>
</table>

## The four tabs

| Tab | What it is for |
|---|---|
| **Sync** | Choose the player and your music folder, review the plan, copy. |
| **Listening** | What you play, from the player's own log, and free up space by removing the least listened. |
| **Player** | Fix (tidy, merges, broken files, formats), Dupes (duplicates) and Extras (lyrics, covers, playlists). |
| **Settings** | Sync defaults, player options, and **Check for updates**. |

## What it does

**Sync**
- Compares your library with the player and copies **only what is missing**. Run it again and nothing is copied twice.
- Shows **what will change before anything is written**: per album, with sizes and the reason for every replacement.
- Every copied file is flushed to the card and **checked on the card** (its size, and its first and last 64 KB read back) before it is put in place. A failed or interrupted copy never replaces a good file. **Stop** any time; finished files stay.
- When a file on the player is **replaced** (cut off, or different from your library), the old copy is first moved into the hidden undo folder on the player (put back if the new one cannot be moved in), and **Undo** restores it. A sync adds these backups to the current undo session instead of discarding an earlier tidy or clean-up, so they take space on the card until you Undo or Discard. If the player is unplugged mid-sync, an old copy already moved aside stays in `.y1sync/trash` but may not be listed for Undo.
- Checks files first and skips empty, truncated and corrupt ones.
- Shrinks oversized embedded cover art on the copy (your library files are never touched) and adds synced lyrics (`.lrc`) and missing covers on request.
- Speed and time left while it runs; unchanged files are not re-read on later scans, so scanning a full card takes a fraction of a second instead of over a minute.

**Fix what is already on the player**
- **Tidy** names into one `Artist/Album/NN Title` layout and clears the hidden macOS `._*` files the player would list.
- **Albums and artists spelled twice** ("Malcom Todd" / "Malcolm Todd", "The Smashing Pumpkins" / "Smashing Pumpkins") are found and merged by changing only the tags. Merges are **remembered**, so the next sync does not copy the old spelling back.
- **Broken files**: decodes the start and end of every file, finds cut-off copies, replaces them from your library when an intact copy exists.
- **Duplicates**: the same song stored twice. One button cleans up the safe groups (same song, same album) and keeps the best copy; the rest are left for you to decide.
- The player's own **song list** is kept in step, so new files actually show up on it.

**Know your player**
- **Listening**: what you actually play, from the player's own log. Most played artists and albums, never-played albums, and **free up space** by removing the least listened, with Undo, and sync will not put them back.
- **Formats**: every format, bit depth and sample rate on the card, with optional limits for what your player cannot play.

**Safe by design**
Clean-ups (tidy, duplicates, merges, freeing space, removing broken files) delete nothing straight away: files go to a hidden undo folder on the player, and **Undo** puts them back. A file replaced by sync is kept the same way. Audio is **never converted or re-encoded**: only tags and cover art are rewritten, and the audio bytes stay identical.

**Updates**
In **Settings**, **Check for updates** asks GitHub for the latest release. Only when you choose to install does it download the release, check its SHA-256 against the release's `SHA256SUMS.txt`, replace the app and relaunch. Nothing is checked or installed on its own.

## Works with your firmware

The Y1 runs different software. Y1 Sync looks at the card to tell which, and adapts (you can override it per player).

| | Stock Innioasis | JJ Launcher / InniClassic | Rockbox |
|---|---|---|---|
| Formats scanned | mp3 flac wav ogg opus m4a m4b aac ape wma | same | also wv mpc aiff |
| Cover size kept | 500 px | 1000 px | 500 px |
| Player's own song list kept current | – | yes (`.y1_library_cache.json`) | – |
| Play log for the Listening tab | may not exist | `.scrobbler.log` | when its scrobbler is on |

Tested on **InniClassic**. The stock and Rockbox columns come from their documentation;
the stock firmware's exact format list is not published, so it is treated like the
launcher's rather than hiding files on a guess. **Corrections and reports from other
firmware are very welcome** (see [Contributing](CONTRIBUTING.md)).

## Install

### macOS

**Download** the latest `Y1-Sync-<version>-macOS.zip` from [Releases](https://github.com/nerrosha/y1-sync/releases), unzip it and drag **Y1 Sync** to Applications. It runs on macOS 14 or newer, on Apple silicon and Intel. The latest release is v1.0.0, which predates the redesign on this branch.

The app is not notarized (no paid Apple developer account), so the first time macOS says it cannot verify it. Either right-click the app, then **Open**, then **Open**, or run once:

```bash
xattr -dr com.apple.quarantine "/Applications/Y1 Sync.app"
```

The release also has the `y1sync` command-line tool as a separate zip, and `SHA256SUMS.txt` to check the downloads.

**Or build it yourself** (Xcode or the Swift 6 toolchain):

```bash
git clone https://github.com/nerrosha/y1-sync.git
cd y1-sync
./build-app.sh
open "build/Y1 Sync.app"
```

To build this redesign before it is released, add `git checkout feat/groove-puff-redesign` after `cd y1-sync`.

**The player does not mount until you enable USB storage on the player itself.** This is
the usual reason nothing shows up.

### Windows (beta, untested)

There is a Windows version with the same features. It is **built and checked on GitHub's servers only, not on a real PC or a real player**, so expect rough edges and please report them. Get `Y1-Sync-Windows-setup.exe` (or the portable zip) from [Releases](https://github.com/nerrosha/y1-sync/releases); details in [windows/README.md](windows/README.md).

## Using it

1. Connect the player (USB storage on), open the app, pick your music folder.
2. **Scan and compare**: see exactly what would change.
3. **Sync**, or fix things first on the **Player** tab.

### Command line

```bash
y1sync devices                     # connected players
y1sync plan  ~/Music               # dry run: what would be copied
y1sync sync  ~/Music               # copy
y1sync check ~/Music               # broken files, huge covers, tag problems
y1sync tidy [--apply]              # tidy what is on the player (dry run by default)
y1sync health [--repair]           # find files on the player that will not play
y1sync artists | albums            # names spelled twice
y1sync formats                     # formats on the card, firmware, scan speed
y1sync listening                   # what you play, from the player's log
y1sync dupes <folder> [--apply]    # same song stored twice (dry run by default)
y1sync undo [--apply]              # restore the last cleanup
```

`dupes --apply` only removes the extra copies in the **safe** groups (same song, same album, the kept copy plays); the others are listed as "check first" and left alone. Add `--all` to clean every group. Removed files go to the undo folder.

The tool only picks a volume that looks like a Y1 (a `Music`, `.rockbox` or `Y1_Themes` folder, or `.y1_library_cache.json`). To use a drive or `--to` folder without any of these, add `--allow-unmarked`. `plan` and `sync` apply the merges remembered by the app.

Run `y1sync help` for all commands and options.

<details>
<summary><b>How it works, and why</b></summary>

- **Plain files.** The Y1 mounts as USB mass storage, so this is ordinary file access to `/Volumes/<name>`, no drivers.
- **FAT32.** Names are normalised for FAT (forbidden characters, trailing dots, reserved names) and compared case-insensitively, otherwise every sync would re-copy the whole library.
- **FLAC and M4A are parsed directly**, because the system tag API does not expose Vorbis comments. Tag edits stream the audio through untouched.
- **"Already there" is decided by the audio**, not the file size: tags are rewritten on the way across, so a correctly synced file is almost never the same size as its source.
- **macOS litter.** Writing to FAT creates hidden `._name` files that macOS hides from itself but the player lists. They are found by probing sibling paths.
- **Broken files** are caught by decoding, not by headers: random bytes contain valid MP3 frame syncs. The ends of FLAC files are checked cheaply from the frame headers.
- **Scan cache.** Per file, size and modification time decide whether tags and health are read again (stored on your Mac, never on the player).
- **Online lookups are opt-in**: lyrics from [LRCLIB](https://lrclib.net), covers from the [Cover Art Archive](https://coverartarchive.org). They send artist, album and track names to those services.

</details>

<details>
<summary><b>For developers</b></summary>

```
Sources/Y1SyncCore/    engine, no UI, fully tested
Sources/y1sync/        command-line tool
Sources/Y1SyncAppUI/   SwiftUI views and models
Sources/Y1SyncApp/     thin executable that launches the UI
Tests/                 XCTest
docs/                  static project page (index.html)
```

```bash
swift build
swift test          # needs full Xcode for XCTest: DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
./check.command     # builds the app + CLI and runs the tests (log in check-log.txt)
```

No third-party dependencies. Tag rewriting is covered by tests that assert the audio payload survives byte for byte.

</details>

## License

The code is [MIT](LICENSE). Third-party files keep their own terms:

- `Resources/Fonts/PixelifySans-*`: SIL Open Font License 1.1 (`PixelifySans-OFL.txt`).
- Interface sounds are optional: put your own files in `Resources/Sounds` (see `Resources/Sounds/README.txt`). Without them the app is silent.

## Support

Y1 Sync is free and stays free. If it saved you time, you can [buy the author a coffee on Ko-fi](https://ko-fi.com/nerrosha). Thank you!

## Contact

Ideas, bug reports and offers: nerrosha4ever@gmail.com
