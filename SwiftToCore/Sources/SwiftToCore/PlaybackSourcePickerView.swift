#if canImport(SwiftUI)
import SwiftUI

/// Lightweight result picker for provider results.
/// The caller starts playback only after the user taps a specific row.
@available(iOS 16.0, *)
public struct PlaybackSourcePickerView: View {
    private let candidates: [PlaybackSourceCandidate]
    private let onSelect: (PlaybackSourceCandidate) -> Void

    public init(
        candidates: [PlaybackSourceCandidate],
        onSelect: @escaping (PlaybackSourceCandidate) -> Void
    ) {
        self.candidates = candidates
        self.onSelect = onSelect
    }

    public var body: some View {
        List {
            if candidates.isEmpty {
                VStack(spacing: 8) {
                    Label("No playable sources", systemImage: "video.slash")
                        .font(.headline)
                    Text("Try another provider or check the addon configuration.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
            } else {
                Section("Choose a source") {
                    ForEach(candidates) { candidate in
                        Button {
                            onSelect(candidate)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: candidate.kind == .torrentMagnet
                                      ? "arrow.down.circle"
                                      : "play.rectangle")
                                    .font(.title2)
                                    .frame(width: 30)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(candidate.title)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)

                                    HStack(spacing: 6) {
                                        Text(candidate.provider)
                                        if let quality = candidate.quality, !quality.isEmpty {
                                            Text("•")
                                            Text(quality)
                                        }
                                        Text("•")
                                        Text(candidate.kind == .torrentMagnet ? "Torrent" : "Direct")
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                    if let detail = candidate.detail, !detail.isEmpty {
                                        Text(detail)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }

                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Play this source")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Playback sources")
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
