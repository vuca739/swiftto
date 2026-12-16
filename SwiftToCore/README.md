# SwiftToCore

Platform-neutral playback and torrent coordination primitives for SwiftTo.

Run tests with:

```sh
swift test --package-path SwiftToCore
```

HTTPByteRangeResponse prepares the metadata for an HTTP 206 response. It does not open a socket or read torrent data; those belong to the app-side playback bridge.
