//
// SwiftTo source discovery sheet for configured Stremio-compatible addons.
//

import SwiftUI
import SwiftToCore

@available(iOS 16.0, *)
struct StreamSourcePickerSheet: View {
    let addons: [StremioAddonConfiguration]
    let contentType: StremioContentType
    let contentID: String
    let onSelect: (PlaybackSourceCandidate) -> Void

    @Environment(\.dismiss)
    private var dismiss

    @State
    private var results: [StremioAddonSearchResult] = []
    @State
    private var isLoading = true

    private let client = StremioAddonClient()

    private var candidates: [PlaybackSourceCandidate] {
        results.flatMap(\.candidates)
    }

    private var addonErrors: [StremioAddonSearchResult] {
        results.filter { $0.errorDescription != nil }
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Searching configured sources…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if candidates.isEmpty {
                    ContentUnavailableViewCompat(errors: addonErrors)
                } else {
                    PlaybackSourcePickerView(candidates: candidates) { candidate in
                        onSelect(candidate)
                        dismiss()
                    }
                }
            }
            .navigationTitle("Choose a link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .task(id: contentID) {
            await loadSources()
        }
    }

    @MainActor
    private func loadSources() async {
        isLoading = true
        results = await client.search(
            addons: addons,
            contentType: contentType,
            contentID: contentID
        )
        isLoading = false
    }
}

@available(iOS 16.0, *)
private struct ContentUnavailableViewCompat: View {
    let errors: [StremioAddonSearchResult]

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image(systemName: "video.slash")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("No playable links found")
                    .font(.headline)
                Text("Try another addon or check its configuration.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if !errors.isEmpty {
                    Divider()
                    ForEach(errors) { result in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(result.addonName)
                                .font(.subheadline.weight(.medium))
                            Text(result.errorDescription ?? "Unavailable")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
        }
    }
}
