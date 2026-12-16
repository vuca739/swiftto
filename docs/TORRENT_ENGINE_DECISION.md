# Torrent engine decision (2026-12-16)

## Candidate reviewed: XITRIX/iTorrent

Repository: https://github.com/XITRIX/iTorrent

The current iTorrent README documents magnet links, .torrent files, sequential download for video playback, and LibTorrent as its torrent core. The app is MIT-licensed. Its torrent implementation is split into a separate Git submodule, `XITRIX/LibTorrent-Swift`.

Submodule: https://github.com/XITRIX/LibTorrent-Swift

### Findings
- The wrapper is an Objective-C++ / Swift framework around libtorrent.
- It exposes session, magnet, torrent handle, file-entry, and file-priority APIs.
- The wrapper repository tree does not currently show a LICENSE file or SPDX declaration.
- The upstream libtorrent dependency has its own license, but that does not automatically license the separate Swift/Objective-C++ wrapper.

### Decision
Do not copy or vendor `LibTorrent-Swift` into SwiftTo until its author clarifies the wrapper's reuse license. Do not import the complete iTorrent app: it includes unrelated app UI, analytics/crash reporting, ads, and background behavior that SwiftTo does not need.

### Preferred implementation route
Build a narrow SwiftTo-owned adapter against the upstream libtorrent core under its applicable license, or obtain explicit permission to use the XITRIX wrapper. Keep the adapter isolated behind `TorrentEngine` so the app UI and playback coordinator do not depend on a particular engine.

### Requirements before accepting an engine
- iOS 16 deployment and arm64 device build (A9X).
- Magnet (BTIH/BTMH) and .torrent metadata support.
- Per-file selection and sequential piece priority.
- File read access while pieces are arriving.
- Explicit caps for peers, memory cache, disk cache, and active torrents.
- Pause/stop must release sockets, file handles, and temporary cache.
- License and all transitive native dependencies audited.
- No background-audio or microphone workaround to keep downloads alive.

## Playback bridge contract

The local bridge must support HTTP byte ranges because AVPlayer may request partial media data. `HTTPByteRange` now parses single-range requests, including open-ended and suffix ranges. It is only a tested parser; a local HTTP listener, response writer, and engine-backed random-access file reader are still outstanding.
