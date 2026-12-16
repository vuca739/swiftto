# SwiftTo

A Swiftfin-based iPad app for a unified Jellyfin and standalone torrent viewing experience.

## Target device
- iPad Pro 9.7-inch (A1673)
- iPadOS 16.7.x
- Apple A9X, 2 GB RAM

## Product goals
- Jellyfin playback when a server is available.
- Standalone torrent input: magnet links and .torrent files.
- AIOStreams / Comet stream discovery.
- No mandatory Jellyfin server, always-on PC/VPS, or debrid account.
- Foreground-first torrent playback; iOS may suspend background work.
- Bounded memory and disk cache, one active torrent session.
- Subtitles and watch history.

## Implemented in SwiftToCore
- [x] Magnet URI validation (BTIH and BTMH).
- [x] .torrent file URL validation.
- [x] Single-session playback coordinator and engine adapter contract.
- [x] Constrained-device policy defaults: 32 MiB memory buffer, 512 MiB disk-cache cap, 16 peers.
- [x] HTTP byte-range parser for the future local playback bridge.\n- [x] Bounded byte-range-to-piece deadline planner with look-ahead and per-request piece cap.
- [x] Unit tests for source validation, resource policy, and byte ranges.

## Not implemented yet
- [ ] A concrete, license-cleared torrent engine.
- [ ] Local HTTP server connected to AVPlayer and engine file reads.
- [ ] Sequential piece scheduling, peer/resource caps enforced by the engine.
- [ ] AIOStreams / Comet discovery and result normalization.
- [ ] SwiftToCore integration into the Swiftfin app target and UI.
- [ ] Subtitle selection, watch history, full iOS build and A9X device playback test.

## Engine evaluation
See [Torrent engine decision](docs/TORRENT_ENGINE_DECISION.md). The iTorrent app demonstrates magnet/.torrent support and sequential video download, but its LibTorrent-Swift submodule currently has no explicit license file or SPDX declaration. SwiftTo will not copy or vendor that wrapper until its reuse terms are clarified. This avoids silently importing code with unclear licensing.

## Important limitations
The current TorrentEngine is an interface, not a working downloader. The resource values are policy defaults until a concrete engine enforces them. No claim of playable torrent streaming or completed IPA is made yet.

## Upstream
Swiftfin source is in `Vendor/Swiftfin`. See `Vendor/Swiftfin/UPSTREAM.md` and its `LICENSE.md`.
