# Native libtorrent build

SwiftTo pins upstream libtorrent 2.0.16 at
`c7789c71b312760e31b4ea5a11104fb2070f043a` (upstream `RC_2_0` at the time
of selection). Its upstream `COPYING` file contains the BSD 3-Clause license.

The GitHub Actions workflow `.github/workflows/libtorrent-ios.yml` builds a
static iOS device library for arm64 with an iOS 16 deployment target and packages
it as an XCFramework. It includes Boost headers because libtorrent's public C++
headers depend on Boost headers. License notices for both dependencies are
packaged alongside the artifact.

## Current build profile and known limitation

- Mainline DHT, protocol extensions, and piece-deadline streaming are enabled.
- The build intentionally disables OpenSSL, GnuTLS, and Libgcrypt discovery so
  that host-built Homebrew libraries cannot accidentally be linked into an
  iOS device binary. This means HTTPS tracker URLs are not supported by this
  first native build. Peer protocol encryption remains enabled using
  libtorrent's built-in fallback implementation.
- This is an iOS-device arm64 slice, not an iOS Simulator slice. The target
  device is the A9X iPad Pro 9.7 running iPadOS 16.7.x.
- The artifact is a native dependency only. SwiftTo still needs its own
  Objective-C++/C bridge, engine-backed random-access reads, local HTTP range
  server, AVPlayer integration, and app UI before it can play torrents.

Run manually from the Actions tab using **Build libtorrent for iOS**. The
artifact is retained for 14 days.
