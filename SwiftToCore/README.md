# SwiftToCore

Platform-neutral playback and torrent coordination primitives for SwiftTo.

## Source selection

Provider results are represented by `PlaybackSourceCandidate`. Each result carries
its provider, playable URL, source type, optional quality and descriptive metadata.
`PlaybackSourceCatalog` preserves the returned choices and requires an explicit
candidate ID when selecting a result. It never falls back to the first result when
the requested ID is missing.

This is the core selection contract for the future AIOStreams/Comet results screen:
the user sees all playable results and taps the exact link to play. Direct HTTP(S)
streams and validated BitTorrent magnet links are supported as candidate types.
A single result can be opened directly; multiple results are exposed as
`chooseSource` for a user-facing picker.

## Tests

Run with:

```sh
swift test --package-path SwiftToCore
```

HTTPByteRangeResponse prepares the metadata for an HTTP 206 response. It does not
open a socket or read torrent data; those belong to the app-side playback bridge.
