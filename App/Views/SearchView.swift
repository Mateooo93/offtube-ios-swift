// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
import SwiftUI
import UIKit

struct SearchView: View {
    @EnvironmentObject var store: VaultStore
    @State private var query = ""

    var body: some View {
        let theme = store.theme

        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(theme.muted)
                        TextField("Search YouTube, @handle, or paste link", text: $query)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .onSubmit { runSearch() }
                        if !query.isEmpty {
                            Button { query = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(theme.muted)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(theme.elevated)
                    .cornerRadius(12)

                    Button {
                        if let pasted = UIPasteboard.general.string {
                            query = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                            runSearch()
                        }
                    } label: {
                        Image(systemName: "doc.on.clipboard")
                            .foregroundColor(theme.text)
                            .frame(width: 38, height: 38)
                            .background(theme.elevated)
                            .cornerRadius(10)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if store.searchResults.isEmpty && !store.isSearching {
                            if !store.settings.history.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text("Recent Searches")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(theme.muted)
                                        Spacer()
                                        Button("Clear") { store.clearHistory() }
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(theme.accent)
                                    }

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 8) {
                                            ForEach(store.settings.history, id: \.self) { term in
                                                FilterChip(title: term, icon: "clock", selected: false) {
                                                    query = term
                                                    runSearch()
                                                }
                                            }
                                        }
                                    }
                                }
                                .padding(.horizontal, 14)
                            }

                            if !store.settings.channels.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Saved Channels")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(theme.muted)
                                        .padding(.horizontal, 14)

                                    ForEach(Array(store.settings.channels.sorted(by: { $0.value < $1.value })), id: \.key) { url, name in
                                        HStack {
                                            Button {
                                                query = url
                                                runSearch()
                                            } label: {
                                                Label(name, systemImage: "person.crop.circle.fill")
                                                    .foregroundColor(theme.text)
                                            }
                                            Spacer()
                                            Button {
                                                store.toggleChannel(url: url, name: name, remove: true)
                                            } label: {
                                                Image(systemName: "trash")
                                                    .font(.system(size: 13))
                                                    .foregroundColor(theme.muted)
                                            }
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                        .background(theme.surface)
                                        .cornerRadius(10)
                                        .padding(.horizontal, 14)
                                    }
                                }
                            }

                            if store.settings.history.isEmpty && store.settings.channels.isEmpty {
                                EmptyStateCard(
                                    icon: "magnifyingglass",
                                    title: "Search & Save Offline",
                                    message: "Search YouTube videos, paste a playlist link, enter an @handle, or paste a direct HTTPS media link."
                                )
                            }
                        } else if store.isSearching {
                            VStack(spacing: 12) {
                                ProgressView()
                                    .tint(theme.accent)
                                Text("Searching…")
                                    .font(.subheadline)
                                    .foregroundColor(theme.muted)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                        } else {
                            if store.searchKind == "playlist" && !store.searchResults.isEmpty {
                                Button {
                                    store.playlistImport = PlaylistImportContext(
                                        title: store.searchTitle.isEmpty ? "YouTube Playlist" : store.searchTitle,
                                        items: store.searchResults
                                    )
                                } label: {
                                    HStack {
                                        Image(systemName: "list.bullet.rectangle.fill")
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(store.searchTitle.isEmpty ? "Playlist Found" : store.searchTitle)
                                                .font(.system(size: 14, weight: .bold))
                                            Text("Select videos from \(store.searchResults.count) items")
                                                .font(.system(size: 12))
                                        }
                                        Spacer()
                                        Text("Select")
                                            .font(.system(size: 13, weight: .bold))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(Color.white.opacity(0.22))
                                            .cornerRadius(14)
                                    }
                                    .foregroundColor(.white)
                                    .padding(12)
                                    .background(theme.accent)
                                    .cornerRadius(12)
                                    .padding(.horizontal, 14)
                                }
                            }

                            if store.searchKind == "channel" && !store.searchChannelURL.isEmpty {
                                let saved = store.settings.channels[store.searchChannelURL] != nil
                                HStack {
                                    Text(store.searchTitle.isEmpty ? "Channel" : store.searchTitle)
                                        .font(.headline)
                                        .foregroundColor(theme.text)
                                    Spacer()
                                    Button(saved ? "Saved" : "Save Channel") {
                                        store.toggleChannel(
                                            url: store.searchChannelURL,
                                            name: store.searchTitle,
                                            remove: saved
                                        )
                                    }
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(saved ? theme.elevated : theme.accent)
                                    .foregroundColor(saved ? theme.text : .white)
                                    .cornerRadius(16)
                                }
                                .padding(.horizontal, 14)
                            }

                            LazyVStack(spacing: 10) {
                                ForEach(store.searchResults) { item in
                                    SearchResultRow(item: item)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, 90)
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .background(theme.background.ignoresSafeArea())
            .navigationTitle("Search")
        }
    }

    private func runSearch() {
        store.search(query)
    }
}

private struct SearchResultRow: View {
    @EnvironmentObject var store: VaultStore
    let item: SearchResult

    var body: some View {
        let theme = store.theme

        HStack(alignment: .top, spacing: 10) {
            RemoteThumbnailView(
                url: item.thumbnailURL,
                duration: item.duration,
                width: 128,
                height: 74
            )
            .onTapGesture {
                if !item.video.isEmpty {
                    store.watchOnline(videoId: item.video)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(theme.text)
                    .lineLimit(2)

                if !item.channel.isEmpty {
                    Text(item.channel)
                        .font(.system(size: 11))
                        .foregroundColor(theme.muted)
                        .lineLimit(1)
                }

                let meta = Formatters.metaLine(views: item.views, uploadDate: item.uploadDate)
                if !meta.isEmpty {
                    Text(meta)
                        .font(.system(size: 11))
                        .foregroundColor(theme.muted)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    QualityDownloadButton(title: "Save") { quality in
                        store.enqueueDownloads(rows: [item], quality: quality, playlist: "")
                    }

                    if !item.video.isEmpty {
                        Button {
                            store.watchOnline(videoId: item.video)
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.system(size: 12))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(theme.elevated)
                                .foregroundColor(theme.text)
                                .cornerRadius(16)
                        }
                    }
                }
                .padding(.top, 2)
            }

            Spacer(minLength: 0)
        }
        .padding(8)
        .background(theme.surface)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(theme.border, lineWidth: 1)
        )
    }
}
