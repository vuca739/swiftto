# SwiftTo

A Swiftfin-based iPad app exploring a unified Jellyfin and standalone torrent viewing experience.

## Target device
- iPad Pro 9.7-inch (A1673)
- iPadOS 16.7.x
- Apple A9X, 2 GB RAM

## Product goals
- Jellyfin library playback when a server is available.
- Standalone torrent sources: magnet links and .torrent files.
- AIOStreams / Comet stream discovery integration.
- No mandatory Jellyfin server, always-on PC/VPS, or debrid account.
- Foreground-first torrent playback; iOS may suspend background work.
- Bounded memory and disk cache, with only one active playback session.
- Subtitles and watch history.

## Repository layout
- `Vendor/Swiftfin`: imported official Swiftfin 1.6 source (MPL-2.0).
- `SwiftToCore`: SwiftTo source normalization, torrent input validation, playback coordination, and constrained-device policy.

## Implemented
- [x] Import official Swiftfin 1.6 source into `Vendor/Swiftfin`.
- [x] Normalize magnet and .torrent-file input types.
- [x] Validate magnet info-hash and .torrent file URL type.
- [x] Define constrained-device playback policy: 32 MiB memory buffer, 512 MiB disk cache cap, 16 peer connections.
- [x] Enforce one active torrent session and reject overlapping start transitions.
- [x] Add Swift package unit tests and a macOS CI workflow.

## Not implemented yet
- [ ] Select, license-audit, and integrate a real iOS torrent engine.
- [ ] Connect the SwiftToCore package to the Swiftfin app target and UI.
- [ ] Implement the local HTTP playback bridge and sequential piece scheduling.
- [ ] Add AIOStreams / Comet discovery and result normalization.
- [ ] Add subtitle selection and persistent watch history.
- [ ] Build the complete iOS app and test playback on the A9X iPad.

## Important limitations
The current torrent engine is an interface only; it does not download or play torrents yet. The cache values are policy limits that a concrete engine must enforce. iOS may suspend the app in the background, so torrent playback is foreground-first.

## Upstream
Swiftfin source is in `Vendor/Swiftfin`. See `Vendor/Swiftfin/UPSTREAM.md` and its `LICENSE.md`.
