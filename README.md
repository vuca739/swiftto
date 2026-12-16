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
- Bounded memory and cache, with only one active playback session.
- Subtitles and watch history.

## Architecture direction
1. Keep the Swiftfin client and playback experience as the baseline.
2. Isolate torrent functionality behind a dedicated engine adapter.
3. Normalize Jellyfin and torrent results into a shared playback handoff.
4. Enforce one active torrent and explicit cache limits.
5. Keep stream discovery separate from the playback engine.

## Compatibility and engineering constraints
- Verify the selected Swiftfin revision and deployment target against iPadOS 16 before integration.
- Evaluate torrent engines for license compatibility, iOS sandbox support, ARM64, sequential streaming, and memory footprint.
- Do not claim background downloading while the app is suspended.
- Validate builds and playback on the A9X / 2 GB RAM target.

## Milestones
- [x] Create project repository and document target requirements.
- [ ] Select and pin an iOS 16-compatible Swiftfin baseline.
- [ ] Audit candidate torrent engines and licenses.
- [ ] Add a shared source / playback interface.
- [ ] Add magnet and .torrent ingestion.
- [ ] Add AIOStreams / Comet-compatible discovery.
- [ ] Implement foreground sequential playback and bounded cache.
- [ ] Add subtitles, history, and low-memory behavior.
- [ ] Build and test on the target iPad.

## Current status
Repository initialized. Swiftfin source has not yet been imported, and no torrent engine is integrated.
