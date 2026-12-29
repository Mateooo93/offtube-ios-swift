// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
import SwiftUI

struct ItemDetailSheet: View {
    @EnvironmentObject var store: VaultStore
    @Environment(\.dismiss) private var dismiss

    let itemId: String

    @State private var title = ""
    @State private var notes = ""
    @State private var tags = ""
    @State private var favorite = false
    @State private var later = false
    @State private var watched = false
    @State private var selectedLists: Set<String> = []
    @State private var clipStart: Double = 0
    @State private var clipEnd: Double = 10
    @State private var showClipExporter = false
    @State private var loaded = false

    private var item: VaultItem? {
        store.item(withId: itemId)
    }

    var body: some View {
        let theme = store.theme

        NavigationStack {
            if let item = item {
                Form {
                    Section("Metadata") {
                        TextField("Title", text: $title)
                        TextField("Tags (comma separated)", text: $tags)
                        Toggle("Favorite", isOn: $favorite)
                        Toggle("Watch Later", isOn: $later)
                        Toggle("Watched", isOn: $watched)
                    }

                    Section("Notes") {
                        TextEditor(text: $notes)
                            .frame(minHeight: 90)
                    }

                    if !store.settings.lists.isEmpty {
                        Section("Playlists") {
                            ForEach(store.settings.lists, id: \.self) { listName in
                                Button {
                                    if selectedLists.contains(listName) {
                                        selectedLists.remove(listName)
                                    } else {
                                        selectedLists.insert(listName)
                                    }
                                } label: {
                                    HStack {
                                        Text(listName)
                                            .foregroundColor(theme.text)
                                        Spacer()
                                        if selectedLists.contains(listName) {
                                            Image(systemName: "checkmark")
                                                .foregroundColor(theme.accent)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if !item.bookmarks.isEmpty {
                        Section("Bookmarks") {
                            ForEach(item.bookmarks) { bm in
                                Button {
                                    dismiss()
                                    store.play(item: item, startAt: bm.at)
                                } label: {
                                    HStack {
                                        Text(Formatters.duration(bm.at))
                                            .font(.system(.caption, design: .monospaced).weight(.semibold))
                                            .foregroundColor(theme.accent)
                                        Text(bm.label)
                                            .foregroundColor(theme.text)
                                    }
                                }
                            }
                        }
                    }

                    Section("Tools") {
                        if !item.audio {
                            Button {
                                store.exportAudio(item: item)
                                dismiss()
                            } label: {
                                Label("Extract M4A Audio Copy", systemImage: "waveform")
                            }

                            if item.duration > 2 {
                                Button {
                                    clipStart = 0
                                    clipEnd = Double(min(item.duration, 30))
                                    showClipExporter = true
                                } label: {
                                    Label("Export Video Clip", systemImage: "scissors")
                                }
                            }
                        }

                        if !item.videoId.isEmpty {
                            Menu {
                                ForEach(AudioLanguagePreset.allCases) { preset in
                                    Button(preset.label) {
                                        store.redownloadInLanguage(item: item, languageCode: preset.rawValue)
                                        dismiss()
                                    }
                                }
                            } label: {
                                Label("Re-download in Another Language", systemImage: "globe")
                            }
                        }

                        Button(role: .destructive) {
                            store.delete(item: item)
                            dismiss()
                        } label: {
                            Label("Delete From Vault", systemImage: "trash")
                        }
                    }

                    Section("File Info") {
                        LabeledContent("Channel", value: item.channel.isEmpty ? "Local" : item.channel)
                        LabeledContent("Duration", value: Formatters.duration(item.duration))
                        LabeledContent("Size", value: Formatters.bytes(item.size))
                        if !item.audioLanguage.isEmpty {
                            LabeledContent("Audio Track", value: AudioLanguagePreset.labelFor(code: item.audioLanguage))
                        }
                        if item.views > 0 {
                            LabeledContent("Views", value: Formatters.views(item.views))
                        }
                        if !item.uploadDate.isEmpty {
                            LabeledContent("Published", value: Formatters.uploadDate(item.uploadDate))
                        }
                    }
                }
                .navigationTitle("Video Details")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            saveChanges()
                            dismiss()
                        }
                        .fontWeight(.semibold)
                    }
                }
                .sheet(isPresented: $showClipExporter) {
                    clipExportSheet(item: item)
                }
                .onAppear {
                    guard !loaded else { return }
                    loaded = true
                    title = item.title
                    notes = item.notes
                    tags = item.tags
                    favorite = item.favorite
                    later = item.later
                    watched = item.watched
                    selectedLists = Set(item.lists)
                }
            } else {
                Text("Video not found.")
            }
        }
    }

    private func saveChanges() {
        store.edit(id: itemId, patch: [
            "title": title,
            "notes": notes,
            "tags": tags,
            "favorite": favorite,
            "later": later,
            "watched": watched,
            "lists": Array(selectedLists),
        ])
        store.showToast("Saved changes")
    }

    private func clipExportSheet(item: VaultItem) -> some View {
        let maxDur = max(2.0, Double(item.duration))
        return NavigationStack {
            Form {
                Section("Clip Range") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Start: \(Formatters.duration(Int(clipStart)))")
                            .font(.system(.subheadline, design: .monospaced))
                        Slider(value: $clipStart, in: 0...(maxDur - 1), step: 1)
                            .tint(store.theme.accent)
                            .onChange(of: clipStart) { newStart in
                                if clipEnd <= newStart + 1 {
                                    clipEnd = min(maxDur, newStart + 1)
                                }
                            }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("End: \(Formatters.duration(Int(clipEnd)))")
                            .font(.system(.subheadline, design: .monospaced))
                        Slider(value: $clipEnd, in: 1...maxDur, step: 1)
                            .tint(store.theme.accent)
                            .onChange(of: clipEnd) { newEnd in
                                if clipStart >= newEnd - 1 {
                                    clipStart = max(0, newEnd - 1)
                                }
                            }
                    }
                    LabeledContent("Clip Length", value: Formatters.duration(max(1, Int(clipEnd - clipStart))))
                }
            }
            .navigationTitle("Export Clip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showClipExporter = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Export") {
                        store.exportClip(item: item, start: Int(clipStart), end: Int(clipEnd))
                        showClipExporter = false
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
