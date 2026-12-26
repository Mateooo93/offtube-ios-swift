import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: VaultStore
    @State private var confirmCleanup = false

    var body: some View {
        let theme = store.theme
        let total = max(Int64(1), store.totalStorageBytes)
        let videoFrac = Double(store.videoStorageBytes) / Double(total)
        let audioFrac = Double(store.audioStorageBytes) / Double(total)

        NavigationStack {
            Form {
                Section("Storage") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Vault Size")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(Formatters.bytes(store.totalStorageBytes))
                                .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                        }

                        GeometryReader { geo in
                            HStack(spacing: 1) {
                                Rectangle()
                                    .fill(theme.accent)
                                    .frame(width: geo.size.width * videoFrac)
                                Rectangle()
                                    .fill(Color.blue)
                                    .frame(width: geo.size.width * audioFrac)
                                Rectangle()
                                    .fill(theme.elevated)
                            }
                        }
                        .frame(height: 8)
                        .cornerRadius(4)

                        HStack(spacing: 14) {
                            Label("Video \(Formatters.bytes(store.videoStorageBytes))", systemImage: "circle.fill")
                                .font(.caption)
                                .foregroundColor(theme.accent)
                            Label("Audio \(Formatters.bytes(store.audioStorageBytes))", systemImage: "circle.fill")
                                .font(.caption)
                                .foregroundColor(.blue)
                        }
                    }
                    .padding(.vertical, 4)

                    Button(role: .destructive) {
                        confirmCleanup = true
                    } label: {
                        Label("Clean Watched Non-Favorites", systemImage: "trash")
                    }
                }

                Section("Downloads & Network") {
                    Toggle("Offline Mode", isOn: Binding(
                        get: { store.settings.offline },
                        set: { store.updateSettings(offline: $0) }
                    ))
                    .tint(theme.accent)

                    Picker("Default Quality", selection: Binding(
                        get: { store.settings.defaultQuality },
                        set: { store.updateSettings(defaultQuality: $0) }
                    )) {
                        ForEach(VideoQuality.allCases) { q in
                            Text(q.label).tag(q.rawValue)
                        }
                    }

                    Stepper(
                        "Concurrent Downloads: \(store.settings.maxConcurrent)",
                        value: Binding(
                            get: { store.settings.maxConcurrent },
                            set: { store.updateSettings(maxConcurrent: $0) }
                        ),
                        in: 1...3
                    )

                    Button("Clear Search History") {
                        store.clearHistory()
                        store.showToast("Search history cleared")
                    }
                }

                Section("Appearance") {
                    Picker("Theme", selection: Binding(
                        get: { store.settings.theme },
                        set: { store.updateSettings(theme: $0) }
                    )) {
                        ForEach(ThemePalette.all, id: \.name) { palette in
                            Text(palette.label).tag(palette.name)
                        }
                    }
                }

                Section("About") {
                    LabeledContent("App", value: "OffTube SwiftUI")
                    LabeledContent("Version", value: "2.0.0")
                    LabeledContent("Items", value: "\(store.items.count)")
                    LabeledContent("Playlists", value: "\(store.settings.lists.count)")
                    LabeledContent("Engine", value: "SwiftUI + AVKit + Python/yt-dlp")
                }
            }
            .navigationTitle("Settings")
            .confirmationDialog(
                "Remove all watched videos that aren't favorited?",
                isPresented: $confirmCleanup,
                titleVisibility: .visible
            ) {
                Button("Clean Watched Videos", role: .destructive) {
                    store.cleanupWatched()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}
