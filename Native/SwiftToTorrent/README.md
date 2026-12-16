# SwiftToTorrent native bridge

This C ABI wraps the pinned libtorrent 2.0.16 build for Swift callers.

## Current API

- One session and one active torrent per engine instance.
- Magnet input, DHT discovery and bounded peer count.
- Metadata status and torrent file listing.
- File byte-range to piece mapping.
- Playback piece deadlines and bounded piece reads.
- Native methods are synchronous; Swift must call piece reads off the main thread.
- The app is responsible for a bounded piece cache and local HTTP byte-range server.

The current bridge intentionally does not expose background downloading, multiple
simultaneous torrents, tracker credential management, or a local HTTP server.
The local HTTP server and AVPlayer handoff are the next integration layer.

## Build

The Build libtorrent for iOS workflow builds libtorrent for iOS 16 arm64, compiles
this bridge against the staged libtorrent and Boost headers, combines the static
archives, and uploads SwiftToTorrent.xcframework.
