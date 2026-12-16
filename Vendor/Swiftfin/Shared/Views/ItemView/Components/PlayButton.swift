//
// Swiftfin is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Jellyfin & Jellyfin Contributors
//

import Defaults
import JellyfinAPI
import Logging
import SwiftUI
#if os(iOS)
import VLCUI
import SwiftToCore
import UniformTypeIdentifiers
#endif

struct PlayButton: View {

    @Default(.accentColor)
    private var accentColor

    @ObservedObject
    var provider: ItemContentGroupProvider

    @Router
    private var router

    #if os(iOS)
    @State
    private var isPresentingTorrentPlayback = false
    #endif

    private var mediaSource: String? {
        guard provider.mediaPlayerItemProvider?.item.mediaSources?.count ?? 0 > 1 else { return nil }
        return provider.mediaPlayerItemProvider?.mediaSource?.displayTitle
    }

    private var mediaSourceSelection: Binding<MediaSourceInfo?> {
        Binding(
            get: { provider.mediaPlayerItemProvider?.mediaSource },
            set: provider.selectMediaSource
        )
    }

    private func play(fromBeginning: Bool = false) {
        let mediaPlayerItemProvider = if fromBeginning {
            provider.mediaPlayerItemProvider?.modifyingItem {
                $0.userData?.playbackPositionTicks = 0
            }
        } else {
            provider.mediaPlayerItemProvider
        }

        guard let mediaPlayerItemProvider else {
            provider.logger.error("Play selected with no playback item provider")
            return
        }

        let queue: (any MediaPlayerQueue)? = mediaPlayerItemProvider.item.type == .episode ?
            EpisodeMediaPlayerQueue(episode: mediaPlayerItemProvider.item) : nil

        router.route(
            to: .videoPlayer(
                provider: mediaPlayerItemProvider,
                queue: queue
            )
        )
    }

    @ViewBuilder
    private var versionMenu: some View {
        if let mediaSources = provider.mediaPlayerItemProvider?.item.mediaSources,
           mediaSources.count > 1
        {
            Menu {
                Picker(
                    L10n.version,
                    sources: mediaSources,
                    selection: mediaSourceSelection,
                    noneStyle: nil
                )
            } label: {
                #if os(tvOS)
                let shape: Rectangle = .rect
                #else
                let shape: RoundedRectangle = .rect(cornerRadius: 10, style: .circular)
                #endif

                Label {
                    Text(L10n.version)
                } icon: {
                    Image(systemName: "ellipsis")
                    #if os(tvOS)
                        .rotationEffect(.degrees(90))
                    #endif
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .backport
                .glassEffect(
                    .regular.selection(
                        tint: .clear,
                        foregroundColor: .primary
                    ),
                    in: shape
                )
            }
            .foregroundStyle(.primary, .secondary)
            .font(.title3)
            .fontWeight(.semibold)
            .menuStyle(.button)
            .labelStyle(.iconOnly)
            .buttonStyle(BasicHoverButtonStyle())
            #if !os(tvOS)
                .aspectRatio(1, contentMode: .fit)
            #else
                .frame(width: 60)
            #endif
        }
    }

    @ViewBuilder
    private var playButton: some View {
        Button {
            play()
        } label: {
            HStack {
                Image(systemName: "play.fill")

                VStack(spacing: 2) {
                    Text(provider.mediaPlayerItemProvider?.item.playButtonLabel ?? L10n.play)

                    if let mediaSource {
                        Marquee(mediaSource, speed: 40, delay: 3, fade: 5)
                            .font(.caption)
                            .fontWeight(.medium)
                    }
                }
            }
            .font(.callout)
            .fontWeight(.semibold)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .backport
            .glassEffect(
                .regular.selection(
                    tint: accentColor,
                    foregroundColor: accentColor.overlayColor
                ),
                in: .capsule
            )
        }
        .backport
        .buttonBorderShape(.capsule)
        .buttonStyle(BasicHoverButtonStyle())
        .coordinatedFocus(ItemView.Component.play)
        .contextMenu {
            if provider.mediaPlayerItemProvider?.item.userData?.playbackPositionTicks != 0 {
                Button(L10n.playFromBeginning, systemImage: "gobackward") {
                    play(fromBeginning: true)
                }
            }
        }
        .disabled(provider.mediaPlayerItemProvider == nil)
    }

    var body: some View {
        HStack(alignment: .center, spacing: UIDevice.isTV ? 30 : 10) {
            playButton

            #if os(iOS)
            Button {
                isPresentingTorrentPlayback = true
            } label: {
                Label("Torrent", systemImage: "magnet")
                    .font(.callout.weight(.semibold))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .backport
                    .glassEffect(
                        .regular.selection(tint: .gray.opacity(0.3), foregroundColor: .primary),
                        in: .capsule
                    )
            }
            .buttonStyle(BasicHoverButtonStyle())
            .buttonBorderShape(.capsule)
            .sheet(isPresented: $isPresentingTorrentPlayback) {
                TorrentPlaybackSheet(title: provider.item.displayTitle)
            }
            #endif

            versionMenu
        }
        .frame(height: UIDevice.isTV ? 75 : 44)
    }
}


#if os(iOS)
@available(iOS 16.0, *)
private struct TorrentPlaybackSheet: View {
    let title: String

    @Environment(\.dismiss)
    private var dismiss

    @State private var magnetURI = ""
    @State private var files: [TorrentFileDescriptor] = []
    @State private var playbackURL: URL?
    @State private var vlcProxy = VLCVideoPlayer.Proxy()
    @State private var isPreparing = false
    @State private var errorMessage: String?
    @State private var isImportingTorrent = false

    private let engine = NativeTorrentEngine()
    private var torrentType: UTType { UTType(filenameExtension: "torrent") ?? .data }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let playbackURL {
                    VLCVideoPlayer(configuration: vlcConfiguration(for: playbackURL))
                        .proxy(vlcProxy)
                        .frame(minHeight: 220)
                }

                if files.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Magnet link")
                            .font(.headline)
                        TextField("magnet:?xt=urn:btih:…", text: $magnetURI, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .lineLimit(2...4)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        Button {
                            Task {
                                do {
                                    let input = try TorrentInput.parseMagnet(magnetURI)
                                    await prepare(input)
                                } catch {
                                    errorMessage = error.localizedDescription
                                }
                            }
                        } label: {
                            Label("Find torrent files", systemImage: "magnifyingglass")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(magnetURI.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isPreparing)

                        Button {
                            isImportingTorrent = true
                        } label: {
                            Label("Open .torrent file", systemImage: "doc")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(isPreparing)
                    }
                    .padding(.horizontal)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Choose the video file to play")
                            .font(.headline)
                        Text("No file is selected automatically.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        List(files) { file in
                            Button {
                                Task { await play(file) }
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(URL(fileURLWithPath: file.path).lastPathComponent)
                                        .font(.body)
                                        .lineLimit(2)
                                    Text(ByteCountFormatter.string(fromByteCount: file.size, countStyle: .file))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .disabled(isPreparing)
                        }
                        .listStyle(.plain)
                    }
                    .padding(.horizontal)
                }

                if isPreparing {
                    ProgressView("Preparing torrent…")
                        .padding(.bottom)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Spacer(minLength: 0)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if !files.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("New link") {
                            Task {
                                await engine.stop()
                                vlcProxy.stop()
                                playbackURL = nil
                                files = []
                                errorMessage = nil
                            }
                        }
                    }
                }
            }
        }
        .fileImporter(
            isPresented: $isImportingTorrent,
            allowedContentTypes: [torrentType],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls):
                guard let url = urls.first else { return }
                Task {
                    do {
                        let input = try TorrentInput.fromTorrentFile(url)
                        await prepare(input)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            case let .failure(error):
                errorMessage = error.localizedDescription
            }
        }
        .onDisappear {
            vlcProxy.stop()
            Task { await engine.stop() }
        }
    }

    @MainActor
    private func prepare(_ input: TorrentInput) async {
        isPreparing = true
        errorMessage = nil
        files = []
        do {
            let foundFiles = try await engine.prepare(input: input, policy: .constrainedDevice)
            files = foundFiles
            if foundFiles.isEmpty {
                errorMessage = "No playable video files were found."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isPreparing = false
    }

    private func vlcConfiguration(for url: URL) -> VLCVideoPlayer.Configuration {
        var configuration = VLCVideoPlayer.Configuration(url: url)
        configuration.autoPlay = true
        return configuration
    }

    @MainActor
    private func play(_ file: TorrentFileDescriptor) async {
        isPreparing = true
        errorMessage = nil
        do {
            let url = try await engine.play(file: file)
            playbackURL = url
        } catch {
            errorMessage = error.localizedDescription
        }
        isPreparing = false
    }
}
#endif
