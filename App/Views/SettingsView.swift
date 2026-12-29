// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: VaultStore
    @State private var confirmCleanup = false
    @State private var showFolderPicker = false
    @State private var pendingVaultURL: URL?
    @State private var showVaultLinkChoice = false
    @State private var pendingFolderHasExisting = false

    var body: some View {
        let theme = store.theme
        let total = max(Int64(1), store.totalStorageBytes)
        let videoFrac = Double(store.videoStorageBytes) / Double(total)
        let audioFrac = Double(store.audioStorageBytes) / Double(total)

        NavigationStack {
            Form {
                Section {
                    HStack {
                        Label(
                            store.isUsingSharedVault ? store.sharedVaultName : "Internal App Storage",
                            systemImage: store.isUsingSharedVault ? "folder.fill" : "internaldrive"
                        )
                        .foregroundColor(store.isUsingSharedVault ? .green : theme.text)
                        Spacer()
                        if store.isMigratingVault {
                            ProgressView()
                        } else {
                            Text(store.isUsingSharedVault ? "Protected" : "Wiped on delete")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(store.isUsingSharedVault ? .green : .orange)
                        }
                    }

                    Button {
                        showFolderPicker = true
                    } label: {
                        Label(
                            store.isUsingSharedVault ? "Change Shared Vault Folder" : "Choose Shared Vault Folder",
                            systemImage: "folder.badge.plus"
                        )
                    }
                    .disabled(store.isMigratingVault)

                    if store.isUsingSharedVault {
                        Button(role: .destructive) {
                            store.unlinkSharedVault()
                        } label: {
                            Label("Switch Back to Internal Storage", systemImage: "arrow.uturn.backward")
                        }
                    }
                } header: {
                    Text("Shared Vault (Survives App Delete)")
                } footer: {
                    Text("Pick a folder like On My iPhone → OffTubeVault. Updating via SideStore already keeps your videos, and linking a shared Files folder keeps every video even if you delete and reinstall the app.")
                }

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

                Section {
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

                    Picker("Audio Language", selection: Binding(
                        get: { store.settings.audioLanguage },
                        set: { store.updateSettings(audioLanguage: $0) }
                    )) {
                        ForEach(AudioLanguagePreset.allCases) { lang in
                            Text(lang.label).tag(lang.rawValue)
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
                } header: {
                    Text("Downloads & Audio")
                } footer: {
                    Text("\"Original\" avoids YouTube's AI auto-dubbed tracks (like random Arabic dubs).")
                }

                Section {
                    LabeledContent("yt-dlp Engine", value: store.ytdlpVersion)

                    if store.ytdlpHasUpdate && !store.ytdlpLatestVersion.isEmpty {
                        Button {
                            store.updateYtdlp()
                        } label: {
                            HStack {
                                Label("Update yt-dlp to \(store.ytdlpLatestVersion)", systemImage: "arrow.down.circle.fill")
                                    .foregroundColor(theme.accent)
                                Spacer()
                                if store.ytdlpChecking {
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(store.ytdlpChecking)
                    } else {
                        Button {
                            store.checkYtdlpUpdate()
                        } label: {
                            HStack {
                                Label("Check for yt-dlp Update", systemImage: "arrow.clockwise")
                                Spacer()
                                if store.ytdlpChecking {
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(store.ytdlpChecking)
                    }

                    Button {
                        store.updateYtdlp()
                    } label: {
                        Label("Install Latest yt-dlp Now", systemImage: "bolt.fill")
                    }
                    .disabled(store.ytdlpChecking || store.settings.offline)

                    Button {
                        store.checkAppUpdate()
                    } label: {
                        HStack {
                            Label("Check App Version", systemImage: "app.badge")
                            Spacer()
                            if store.isCheckingAppUpdate {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(store.isCheckingAppUpdate)

                    if !store.appUpdateStatus.isEmpty {
                        Text(store.appUpdateStatus)
                            .font(.caption)
                            .foregroundColor(theme.muted)
                    }
                } header: {
                    Text("Updates (No Sideloading Needed for yt-dlp)")
                } footer: {
                    Text("iOS blocks apps from overwriting their own Swift binary. yt-dlp updates live in-app with no sideloading. For wireless app updates/7-day refreshes, use SideStore or AltStore.")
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
                    LabeledContent("Version", value: "2.2.0")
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
            .fileImporter(
                isPresented: $showFolderPicker,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    pendingVaultURL = url
                    pendingFolderHasExisting = store.folderHasExistingVault(url)
                    if pendingFolderHasExisting || !store.items.isEmpty {
                        showVaultLinkChoice = true
                    } else {
                        store.linkSharedVault(url: url, copyExisting: false)
                    }
                }
            }
            .confirmationDialog(
                pendingFolderHasExisting
                    ? "This folder already has an OffTube vault. Use it directly or copy any missing local videos into it?"
                    : "Copy your current videos and playlists into this shared folder?",
                isPresented: $showVaultLinkChoice,
                titleVisibility: .visible
            ) {
                Button("Copy Current Vault & Link") {
                    if let url = pendingVaultURL {
                        store.linkSharedVault(url: url, copyExisting: true)
                    }
                }
                if pendingFolderHasExisting {
                    Button("Use Existing Folder As-Is") {
                        if let url = pendingVaultURL {
                            store.linkSharedVault(url: url, copyExisting: false)
                        }
                    }
                }
                Button("Cancel", role: .cancel) {
                    pendingVaultURL = nil
                }
            }
        }
    }
}
