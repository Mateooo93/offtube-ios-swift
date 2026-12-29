// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: VaultStore
    @EnvironmentObject var player: PlayerManager

    var body: some View {
        let theme = store.theme

        ZStack(alignment: .bottom) {
            TabView(selection: $store.selectedTab) {
                LibraryView()
                    .tabItem {
                        Label("Library", systemImage: "play.rectangle.on.rectangle.fill")
                    }
                    .tag(AppTab.library)

                PlaylistsView()
                    .tabItem {
                        Label("Playlists", systemImage: "list.bullet.rectangle")
                    }
                    .tag(AppTab.playlists)

                SearchView()
                    .tabItem {
                        Label("Search", systemImage: "magnifyingglass")
                    }
                    .tag(AppTab.search)

                DownloadsView()
                    .tabItem {
                        Label("Downloads", systemImage: "arrow.down.circle.fill")
                    }
                    .badge(store.activeDownloadCount)
                    .tag(AppTab.downloads)

                SettingsView()
                    .tabItem {
                        Label("Settings", systemImage: "gearshape.fill")
                    }
                    .tag(AppTab.settings)
            }
            .tint(theme.accent)

            if player.isVisible && !player.isExpanded {
                MiniPlayerBar()
                    .padding(.horizontal, 10)
                    .padding(.bottom, 56)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let toast = store.toastMessage {
                ToastBanner(text: toast)
                    .padding(.bottom, player.isVisible && !player.isExpanded ? 124 : 68)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.2), value: player.isExpanded)
        .animation(.easeOut(duration: 0.2), value: store.toastMessage)
        .background(theme.background.ignoresSafeArea())
        .preferredColorScheme(theme.isLight ? .light : .dark)
        .fullScreenCover(isPresented: $player.isExpanded) {
            PlayerView()
                .environmentObject(store)
                .environmentObject(player)
                .preferredColorScheme(theme.isLight ? .light : .dark)
        }
        .sheet(item: $store.playlistImport) { context in
            PlaylistImportSheet(context: context)
                .environmentObject(store)
                .preferredColorScheme(theme.isLight ? .light : .dark)
        }
        .sheet(item: $store.safariDestination) { destination in
            SafariView(url: destination.url)
                .ignoresSafeArea()
        }
        .alert("Library Error", isPresented: Binding(
            get: { store.failureMessage != nil },
            set: { if !$0 { store.failureMessage = nil } }
        )) {
            Button("OK", role: .cancel) { store.failureMessage = nil }
        } message: {
            Text(store.failureMessage ?? "")
        }
    }
}

private struct MiniPlayerBar: View {
    @EnvironmentObject var store: VaultStore
    @EnvironmentObject var player: PlayerManager

    var body: some View {
        let theme = store.theme
        let item = player.currentItem
        let fraction = player.duration > 0 ? min(1, max(0, player.currentTime / player.duration)) : 0

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if let item = item, let img = store.thumbnail(for: item.id) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 34)
                        .clipped()
                        .cornerRadius(6)
                } else {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(theme.elevated)
                        .frame(width: 56, height: 34)
                        .overlay(
                            Image(systemName: item?.audio == true ? "waveform" : "play.fill")
                                .font(.system(size: 13))
                                .foregroundColor(theme.muted)
                        )
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(item?.title ?? "Playing")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(theme.text)
                        .lineLimit(1)
                    Text("\(Formatters.duration(Int(player.currentTime))) / \(Formatters.duration(Int(player.duration)))")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(theme.muted)
                }

                Spacer(minLength: 4)

                Button {
                    player.togglePlayPause()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 18))
                        .foregroundColor(theme.text)
                        .frame(width: 34, height: 34)
                }

                Button {
                    player.close()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(theme.muted)
                        .frame(width: 30, height: 30)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            SolidRedProgressBar(fraction: fraction, height: 2.5, fillColor: theme.accent)
        }
        .background(theme.surface)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(theme.border, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.38), radius: 10, y: 4)
        .onTapGesture {
            player.expand()
        }
    }
}
