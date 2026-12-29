// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
import SwiftUI
import UIKit

struct PlaylistsView: View {
    @EnvironmentObject var store: VaultStore

    @State private var playlistURL = ""
    @State private var showCreateAlert = false
    @State private var newListName = ""
    @State private var renameTarget: String?
    @State private var renameDraft = ""

    var body: some View {
        let theme = store.theme

        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Import YouTube Playlist")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(theme.text)

                        HStack(spacing: 8) {
                            TextField("Paste YouTube playlist URL…", text: $playlistURL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                .submitLabel(.go)
                                .onSubmit { loadPlaylist() }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(theme.elevated)
                                .cornerRadius(10)

                            Button {
                                if let pasted = UIPasteboard.general.string {
                                    playlistURL = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                                }
                            } label: {
                                Image(systemName: "doc.on.clipboard")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(theme.text)
                                    .frame(width: 38, height: 38)
                                    .background(theme.elevated)
                                    .cornerRadius(10)
                            }
                            .buttonStyle(.plain)

                            Button {
                                loadPlaylist()
                            } label: {
                                if store.isSearching && store.pendingPlaylistOpenFromPlaylists {
                                    ProgressView()
                                        .tint(.white)
                                        .frame(width: 56, height: 38)
                                        .background(theme.accent)
                                        .cornerRadius(10)
                                } else {
                                    Text("Load")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.white)
                                        .frame(width: 56, height: 38)
                                        .background(theme.accent)
                                        .cornerRadius(10)
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(playlistURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        Text("Choose exactly which videos to download, pick quality, and auto-create a playlist.")
                            .font(.system(size: 12))
                            .foregroundColor(theme.muted)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(theme.surface)
                }

                Section {
                    if store.settings.lists.isEmpty {
                        EmptyStateCard(
                            icon: "list.bullet.rectangle",
                            title: "No Local Playlists",
                            message: "Paste a YouTube playlist URL above or create a playlist manually.",
                            buttonTitle: "New Playlist"
                        ) {
                            newListName = ""
                            showCreateAlert = true
                        }
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(store.settings.lists, id: \.self) { name in
                            let members = store.items.filter { $0.lists.contains(name) }
                            let totalDur = members.reduce(0) { $0 + $1.duration }
                            let totalBytes = members.reduce(0) { $0 + $1.size }

                            NavigationLink {
                                PlaylistDetailView(playlistName: name)
                                    .environmentObject(store)
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(theme.elevated)
                                            .frame(width: 52, height: 52)
                                        if let first = members.first, let img = store.thumbnail(for: first.id) {
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 52, height: 52)
                                                .clipped()
                                                .cornerRadius(8)
                                        } else {
                                            Image(systemName: "play.square.stack")
                                                .font(.system(size: 20))
                                                .foregroundColor(theme.muted)
                                        }
                                    }

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(name)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(theme.text)
                                        Text("\(members.count) video\(members.count == 1 ? "" : "s") · \(Formatters.duration(totalDur)) · \(Formatters.bytes(totalBytes))")
                                            .font(.system(size: 12))
                                            .foregroundColor(theme.muted)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    store.deleteList(name)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                Button {
                                    renameTarget = name
                                    renameDraft = name
                                } label: {
                                    Label("Rename", systemImage: "pencil")
                                }
                                .tint(.orange)
                            }
                        }
                    }
                } header: {
                    Text("Saved Playlists")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(theme.background.ignoresSafeArea())
            .navigationTitle("Playlists")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        newListName = ""
                        showCreateAlert = true
                    } label: {
                        Image(systemName: "plus")
                            .foregroundColor(theme.text)
                    }
                }
            }
            .alert("New Playlist", isPresented: $showCreateAlert) {
                TextField("Playlist name", text: $newListName)
                Button("Cancel", role: .cancel) {}
                Button("Create") { store.createList(newListName) }
            }
            .alert("Rename Playlist", isPresented: Binding(
                get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } }
            )) {
                TextField("New name", text: $renameDraft)
                Button("Cancel", role: .cancel) { renameTarget = nil }
                Button("Rename") {
                    if let old = renameTarget {
                        store.renameList(old: old, new: renameDraft)
                    }
                    renameTarget = nil
                }
            }
        }
    }

    private func loadPlaylist() {
        let trimmed = playlistURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.search(trimmed, autoOpenPlaylist: true)
    }
}

private struct PlaylistDetailView: View {
    @EnvironmentObject var store: VaultStore
    let playlistName: String

    private var members: [VaultItem] {
        store.items.filter { $0.lists.contains(playlistName) }
    }

    var body: some View {
        let theme = store.theme

        List {
            if members.isEmpty {
                EmptyStateCard(
                    icon: "tray",
                    title: "Playlist is Empty",
                    message: "Add videos from Library or paste a YouTube playlist URL."
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(members) { item in
                    Button {
                        store.play(item: item)
                    } label: {
                        HStack(spacing: 12) {
                            LocalThumbnailView(item: item, height: 56)
                                .frame(width: 98)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(theme.text)
                                    .lineLimit(2)
                                Text("\(item.channel) · \(Formatters.duration(item.duration))")
                                    .font(.system(size: 12))
                                    .foregroundColor(theme.muted)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            let updated = item.lists.filter { $0 != playlistName }
                            store.edit(id: item.id, patch: ["lists": updated])
                        } label: {
                            Label("Remove", systemImage: "minus.circle")
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .background(theme.background.ignoresSafeArea())
        .navigationTitle(playlistName)
    }
}
