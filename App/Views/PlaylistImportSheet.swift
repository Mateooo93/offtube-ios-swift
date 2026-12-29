// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
import SwiftUI

struct PlaylistImportSheet: View {
    @EnvironmentObject var store: VaultStore
    @Environment(\.dismiss) private var dismiss

    let context: PlaylistImportContext

    @State private var selectedIds: Set<String> = []
    @State private var filterText = ""
    @State private var quality: String = "720"
    @State private var audioLang: String = "original"
    @State private var createPlaylist = true
    @State private var playlistName = ""
    @State private var initialized = false

    private var savedVideoIds: Set<String> {
        Set(store.items.map { $0.videoId }.filter { !$0.isEmpty })
    }

    private var visibleItems: [SearchResult] {
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return context.items }
        return context.items.filter {
            $0.title.lowercased().contains(q) || $0.channel.lowercased().contains(q)
        }
    }

    private var selectedItems: [SearchResult] {
        context.items.filter { selectedIds.contains($0.id) }
    }

    private var selectedDuration: Int {
        selectedItems.reduce(0) { $0 + $1.duration }
    }

    var body: some View {
        let theme = store.theme

        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 10) {
                    TextField("Filter episodes or titles…", text: $filterText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(theme.elevated)
                        .cornerRadius(10)

                    HStack(spacing: 8) {
                        Button("All") {
                            selectedIds = Set(context.items.map { $0.id })
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(theme.elevated)
                        .foregroundColor(theme.text)
                        .cornerRadius(14)

                        Button("Unsaved") {
                            selectedIds = Set(context.items.filter { !savedVideoIds.contains($0.video) }.map { $0.id })
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(theme.elevated)
                        .foregroundColor(theme.text)
                        .cornerRadius(14)

                        Button("None") {
                            selectedIds.removeAll()
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(theme.elevated)
                        .foregroundColor(theme.muted)
                        .cornerRadius(14)

                        Spacer()

                        Text("\(selectedIds.count)/\(context.items.count)")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundColor(theme.muted)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(VideoQuality.allCases) { q in
                                FilterChip(title: q.shortLabel, selected: quality == q.rawValue) {
                                    quality = q.rawValue
                                }
                            }
                            Menu {
                                ForEach(AudioLanguagePreset.allCases) { lang in
                                    Button {
                                        audioLang = lang.rawValue
                                    } label: {
                                        HStack {
                                            Text(lang.label)
                                            if audioLang == lang.rawValue {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "globe")
                                        .font(.system(size: 12, weight: .semibold))
                                    Text(AudioLanguagePreset.labelFor(code: audioLang))
                                        .font(.system(size: 13, weight: .semibold))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(audioLang == "original" ? theme.elevated : theme.text)
                                .foregroundColor(audioLang == "original" ? theme.text : theme.background)
                                .cornerRadius(18)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18)
                                        .stroke(theme.border, lineWidth: audioLang == "original" ? 1 : 0)
                                )
                            }
                        }
                    }

                    Toggle(isOn: $createPlaylist) {
                        Text("Save into playlist")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(theme.text)
                    }
                    .tint(theme.accent)

                    if createPlaylist {
                        TextField("Playlist name", text: $playlistName)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(theme.elevated)
                            .cornerRadius(10)
                    }
                }
                .padding(14)
                .background(theme.surface)

                Divider()

                List {
                    ForEach(visibleItems) { item in
                        let isSelected = selectedIds.contains(item.id)
                        let alreadySaved = savedVideoIds.contains(item.video)

                        Button {
                            if isSelected {
                                selectedIds.remove(item.id)
                            } else {
                                selectedIds.insert(item.id)
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 21))
                                    .foregroundColor(isSelected ? theme.accent : theme.muted)

                                RemoteThumbnailView(
                                    url: item.thumbnailURL,
                                    duration: item.duration,
                                    width: 84,
                                    height: 48
                                )

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(theme.text)
                                        .lineLimit(2)

                                    HStack(spacing: 6) {
                                        Text(item.channel)
                                            .font(.system(size: 11))
                                            .foregroundColor(theme.muted)
                                            .lineLimit(1)

                                        if alreadySaved {
                                            Text("SAVED")
                                                .font(.system(size: 9, weight: .bold))
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(theme.accent.opacity(0.18))
                                                .foregroundColor(theme.accent)
                                                .cornerRadius(3)
                                        }
                                    }
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listStyle(.plain)

                VStack(spacing: 6) {
                    Text("\(selectedIds.count) selected · Total \(Formatters.duration(selectedDuration))")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(theme.muted)

                    Button {
                        let targetList = createPlaylist ? playlistName.trimmingCharacters(in: .whitespacesAndNewlines) : ""
                        store.enqueueDownloads(rows: selectedItems, quality: quality, playlist: targetList, audioLang: audioLang)
                        store.selectedTab = .downloads
                        dismiss()
                    } label: {
                        Text(selectedIds.isEmpty ? "Select Videos" : "Download \(selectedIds.count) Video\(selectedIds.count == 1 ? "" : "s")")
                            .font(.system(size: 15, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(selectedIds.isEmpty ? theme.elevated : theme.accent)
                            .foregroundColor(selectedIds.isEmpty ? theme.muted : .white)
                            .cornerRadius(12)
                    }
                    .disabled(selectedIds.isEmpty)
                }
                .padding(14)
                .background(theme.surface)
            }
            .background(theme.background.ignoresSafeArea())
            .navigationTitle(context.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear {
                guard !initialized else { return }
                initialized = true
                quality = store.settings.defaultQuality
                audioLang = store.settings.audioLanguage
                playlistName = context.title
                selectedIds = Set(context.items.filter { !savedVideoIds.contains($0.video) }.map { $0.id })
                if selectedIds.isEmpty {
                    selectedIds = Set(context.items.map { $0.id })
                }
            }
        }
    }
}
