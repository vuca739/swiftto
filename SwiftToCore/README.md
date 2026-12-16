# SwiftToCore

Platform-neutral playback, source discovery and torrent coordination primitives for SwiftTo.

## Provider discovery and link selection

`StremioAddonClient` queries configured Stremio-compatible addon endpoints, including
Comet and AIOStreams-style addons. It accepts a base URL or a `manifest.json` URL,
fetches the standard `/stream/{type}/{id}.json` endpoint, and limits concurrent addon
requests to four. A failed addon is reported independently and does not discard results
from the other addons.

`StremioStreamParser` converts direct HTTP(S) URLs and BitTorrent info hashes into
playable candidates. `PlaybackSourceCatalog` preserves all returned options and requires
the app to select the exact candidate ID; it never silently falls back to the first link.
`PlaybackSourcePickerView` is the iOS 16+ SwiftUI list component for presenting those
choices. The app should show provider, quality and source type, then start only the row
the user taps.

## Torrent playback

The core includes magnet and `.torrent` input validation, single-session playback
coordination, bounded playback policy, file selection for multi-file torrents, HTTP
byte-range metadata and piece deadline planning. The native libtorrent iOS arm64
XCFramework is built by the GitHub Actions workflow
`Build libtorrent for iOS`.

The XCFramework artifact is a build dependency, not yet an integrated app binary.
The Objective-C++ bridge, local HTTP byte-range server, AVPlayer handoff and final
Swiftfin UI wiring remain separate integration steps.

## Tests

Run with:

```sh
swift test --package-path SwiftToCore
```


## Embedded Torrent Engine

SwiftTo is migrating its native torrent bridge to the MIT-licensed Stremio `enginefs` Rust engine with the pure-Rust `librqbit` backend. The `Native/SwiftToRust` crate exposes a narrow C ABI for magnet and `.torrent` input, file enumeration, and bounded byte-range reads. CI builds device and simulator XCFramework slices before SwiftPM resolution. The existing libtorrent engine remains isolated on `main` until iOS compilation and playback validation pass.
