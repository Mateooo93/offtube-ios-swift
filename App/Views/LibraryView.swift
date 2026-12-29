// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject var store: VaultStore
    @EnvironmentObject var player: PlayerManager

    @State private var selectedFilter = "All"
    @State private var sortBy: LibrarySort = .recent
    @State private var isGridView = true
    @State private var filterText = ""
    @State private var showImporter = false
    @State private var detailItem: VaultItem?

    private var filterOptions: [String] {
        ["All", "Favorites", "Watch Later", "Audio", "Unwatched"] + store.settings.lists
    }

    private var filteredItems: [VaultItem] {
        let query = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matches = store.items.filter { item in
            let chipMatch: Bool
            switch selectedFilter {
            case "All": chipMatch = true
            case "Favorites": chipMatch = item.favorite
            case "Watch Later": chipMatch = item.later
            case "Audio": chipMatch = item.audio
            case "Unwatched": chipMatch = !item.watched
            default: chipMatch = item.lists.contains(selectedFilter)
            }
            guard chipMatch else { return false }
            if query.isEmpty { return true }
            return item.title.lowercased().contains(query)
                || item.channel.lowercased().contains(query)
                || item.tags.lowercased().contains(query)
        }

        switch sortBy {
        case .recent: return matches.sorted { $0.added > $1.added }
        case .played: return matches.sorted { $0.played > $1.played }
        case .title: return matches.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .duration: return matches.sorted { $0.duration > $1.duration }
        case .size: return matches.sorted { $0.size > $1.size }
        case .oldest: return matches.sorted { $0.added < $1.added }
        }
    }

    private let gridColumns = [
        GridItem(.adaptive(minimum: 165, maximum: 260), spacing: 12)
    ]

    var body: some View {
        let theme = store.theme

        NavigationStack {
            VStack(spacing: 0) {
                if !store.items.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(filterOptions, id: \.self) { option in
                                FilterChip(
                                    title: option,
                                    selected: selectedFilter == option
                                ) {
                                    selectedFilter = option
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                }

                ScrollView {
                    if store.items.isEmpty {
                        EmptyStateCard(
                            icon: "film.stack",
                            title: "Your Offline Vault is Empty",
                            message: "Search YouTube to save videos and playlists, or import MP4, M4A, or .offtube files from your iPhone.",
                            buttonTitle: "Search YouTube"
                        ) {
                            store.selectedTab = .search
                        }
                        .padding(.top, 24)
                    } else if filteredItems.isEmpty {
                        EmptyStateCard(
                            icon: "line.3.horizontal.decrease.circle",
                            title: "No Matching Videos",
                            message: "Try switching filters or clearing your search text."
                        )
                    } else if isGridView {
                        LazyVGrid(columns: gridColumns, spacing: 16) {
                            ForEach(filteredItems) { item in
                                LibraryGridCard(item: item) {
                                    store.play(item: item)
                                } onDetail: {
                                    detailItem = item
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 4)
                        .padding(.bottom, 90)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(filteredItems) { item in
                                LibraryListRow(item: item) {
                                    store.play(item: item)
                                } onDetail: {
                                    detailItem = item
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 4)
                        .padding(.bottom, 90)
                    }
                }
            }
            .background(theme.background.ignoresSafeArea())
            .navigationTitle("OffTube")
            .searchable(text: $filterText, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Filter library")
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if store.settings.offline {
                        Image(systemName: "airplane")
                            .foregroundColor(theme.accent)
                    }

                    Menu {
                        ForEach(LibrarySort.allCases) { option in
                            Button {
                                sortBy = option
                            } label: {
                                HStack {
                                    Text(option.rawValue)
                                    if sortBy == option {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .foregroundColor(theme.text)
                    }

                    Button {
                        isGridView.toggle()
                    } label: {
                        Image(systemName: isGridView ? "list.bullet" : "square.grid.2x2")
                            .foregroundColor(theme.text)
                    }

                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                            .foregroundColor(theme.text)
                    }
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.movie, .audio, .mpeg4Movie, .data],
                allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result {
                    store.importFiles(urls: urls)
                }
            }
            .sheet(item: $detailItem) { item in
                ItemDetailSheet(itemId: item.id)
                    .environmentObject(store)
                    .preferredColorScheme(theme.isLight ? .light : .dark)
            }
        }
    }
}

private struct LibraryGridCard: View {
    @EnvironmentObject var store: VaultStore
    let item: VaultItem
    let onPlay: () -> Void
    let onDetail: () -> Void

    var body: some View {
        let theme = store.theme

        VStack(alignment: .leading, spacing: 6) {
            LocalThumbnailView(item: item, height: 102)
                .contentShape(Rectangle())
                .onTapGesture(perform: onPlay)

            HStack(alignment: .top, spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(theme.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    let subtitle = [
                        item.channel,
                        Formatters.views(item.views),
                        Formatters.uploadDate(item.uploadDate),
                    ]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")

                    Text(subtitle.isEmpty ? Formatters.bytes(item.size) : subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(theme.muted)
                        .lineLimit(1)
                }
                .onTapGesture(perform: onPlay)

                Spacer(minLength: 0)

                itemContextMenu
            }
        }
        .contextMenu {
            contextButtons
        }
    }

    private var itemContextMenu: some View {
        Menu {
            contextButtons
        } label: {
            Image(systemName: "ellipsis")
                .rotationEffect(.degrees(90))
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(store.theme.muted)
                .frame(width: 24, height: 24)
        }
    }

    @ViewBuilder
    private var contextButtons: some View {
        Button { onPlay() } label: { Label("Play", systemImage: "play.fill") }
        Button { onDetail() } label: { Label("Details & Edit", systemImage: "slider.horizontal.3") }
        Button { store.toggleFavorite(item) } label: {
            Label(item.favorite ? "Unfavorite" : "Favorite", systemImage: item.favorite ? "star.slash" : "star")
        }
        Button { store.toggleLater(item) } label: {
            Label(item.later ? "Remove Watch Later" : "Watch Later", systemImage: "clock")
        }
        Button { store.toggleWatched(item) } label: {
            Label(item.watched ? "Mark Unwatched" : "Mark Watched", systemImage: "checkmark.circle")
        }
        if !item.audio {
            Button { store.exportAudio(item: item) } label: {
                Label("Extract M4A Audio", systemImage: "waveform")
            }
        }
        Divider()
        Button(role: .destructive) { store.delete(item: item) } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}

private struct LibraryListRow: View {
    @EnvironmentObject var store: VaultStore
    let item: VaultItem
    let onPlay: () -> Void
    let onDetail: () -> Void

    var body: some View {
        let theme = store.theme

        HStack(spacing: 12) {
            LocalThumbnailView(item: item, height: 68)
                .frame(width: 120)
                .onTapGesture(perform: onPlay)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(theme.text)
                    .lineLimit(2)

                let meta = [
                    item.channel,
                    Formatters.bytes(item.size),
                    Formatters.uploadDate(item.uploadDate),
                ]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")

                Text(meta)
                    .font(.system(size: 12))
                    .foregroundColor(theme.muted)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    if item.favorite {
                        Image(systemName: "star.fill").font(.system(size: 10)).foregroundColor(.yellow)
                    }
                    if item.later {
                        Image(systemName: "clock.fill").font(.system(size: 10)).foregroundColor(theme.accent)
                    }
                    if item.watched {
                        Text("Watched")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(theme.muted)
                    }
                    if item.audio {
                        Text("AUDIO")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(theme.elevated)
                            .foregroundColor(theme.muted)
                            .cornerRadius(4)
                    }
                }
            }
            .onTapGesture(perform: onPlay)

            Spacer(minLength: 4)

            Button(action: onDetail) {
                Image(systemName: "ellipsis")
                    .rotationEffect(.degrees(90))
                    .foregroundColor(theme.muted)
                    .frame(width: 28, height: 28)
            }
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
