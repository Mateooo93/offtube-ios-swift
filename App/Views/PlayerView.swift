// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
import SwiftUI

struct PlayerView: View {
    @EnvironmentObject var store: VaultStore
    @EnvironmentObject var player: PlayerManager

    @State private var selectedSection = 0
    @State private var showDetailSheet = false
    @State private var noteDraft = ""
    @State private var loadedItemId = ""
    @State private var dragOffset: CGFloat = 0

    private let speeds: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    var body: some View {
        let theme = store.theme
        let item = player.currentItem

        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height

            VStack(spacing: 0) {
                if isLandscape {
                    ZStack(alignment: .topLeading) {
                        AVPlayerContainer(player: player.avPlayer)
                            .ignoresSafeArea()

                        HStack {
                            Button {
                                player.minimize()
                            } label: {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: 34, height: 34)
                                    .background(Color.black.opacity(0.45))
                                    .clipShape(Circle())
                            }
                            Spacer()
                        }
                        .padding(14)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black)
                } else {
                    // Sleek portrait top video surface (no clunky header bar or duplicate controls)
                    ZStack(alignment: .top) {
                        Color.black.ignoresSafeArea(edges: .top)

                        VStack(spacing: 0) {
                            HStack(spacing: 12) {
                                Button {
                                    player.minimize()
                                } label: {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(.white.opacity(0.92))
                                        .frame(width: 32, height: 32)
                                        .background(Color.white.opacity(0.10))
                                        .clipShape(Circle())
                                }

                                Spacer()

                                Capsule()
                                    .fill(Color.white.opacity(0.32))
                                    .frame(width: 38, height: 4)

                                Spacer()

                                Button {
                                    player.close()
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(.white.opacity(0.92))
                                        .frame(width: 32, height: 32)
                                        .background(Color.white.opacity(0.10))
                                        .clipShape(Circle())
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.top, 4)
                            .padding(.bottom, 6)
                            .contentShape(Rectangle())
                            .gesture(minimizeDragGesture)

                            AVPlayerContainer(player: player.avPlayer)
                                .aspectRatio(16 / 9, contentMode: .fit)
                                .frame(maxWidth: .infinity)
                                .background(Color.black)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)

                    // Scrollable YouTube-style metadata + actions + tabs
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            // Title & metadata
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item?.title ?? "Untitled")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(theme.text)
                                    .fixedSize(horizontal: false, vertical: true)

                                if let item = item {
                                    HStack(spacing: 6) {
                                        let meta = [
                                            item.channel,
                                            Formatters.views(item.views),
                                            Formatters.uploadDate(item.uploadDate),
                                        ]
                                        .filter { !$0.isEmpty }
                                        .joined(separator: " · ")

                                        if !meta.isEmpty {
                                            Text(meta)
                                                .font(.system(size: 13))
                                                .foregroundColor(theme.muted)
                                                .lineLimit(1)
                                        }

                                        if !item.audioLanguage.isEmpty {
                                            Text(AudioLanguagePreset.labelFor(code: item.audioLanguage))
                                                .font(.system(size: 10, weight: .bold))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(theme.elevated)
                                                .foregroundColor(theme.muted)
                                                .cornerRadius(6)
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 14)

                            // Compact horizontal action pill bar
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    if let item = item {
                                        audioLanguageMenu(item: item, theme: theme)
                                    }

                                    Menu {
                                        ForEach(speeds, id: \.self) { s in
                                            Button {
                                                player.setSpeed(s)
                                            } label: {
                                                HStack {
                                                    Text(String(format: "%g×", s))
                                                    if abs(player.rate - s) < 0.01 {
                                                        Image(systemName: "checkmark")
                                                    }
                                                }
                                            }
                                        }
                                    } label: {
                                        actionPillLabel(
                                            title: String(format: "%g×", player.rate),
                                            icon: "speedometer",
                                            active: abs(player.rate - 1.0) > 0.01,
                                            theme: theme
                                        )
                                    }

                                    FilterChip(title: "Bookmark", icon: "bookmark.fill", selected: false) {
                                        player.addBookmark()
                                    }

                                    FilterChip(
                                        title: "Repeat",
                                        icon: "repeat",
                                        selected: player.repeatEnabled
                                    ) {
                                        player.repeatEnabled.toggle()
                                    }

                                    FilterChip(
                                        title: player.loopA == nil ? "A–B" : (player.loopB == nil ? "Set B" : "Loop"),
                                        icon: "repeat.1",
                                        selected: player.loopB != nil
                                    ) {
                                        player.setLoopPoint()
                                    }

                                    Menu {
                                        Button("Off") { player.setSleepTimer(minutes: nil) }
                                        Button("15 minutes") { player.setSleepTimer(minutes: 15) }
                                        Button("30 minutes") { player.setSleepTimer(minutes: 30) }
                                        Button("60 minutes") { player.setSleepTimer(minutes: 60) }
                                        Button("End of video") { player.setSleepEndOfVideo(true) }
                                    } label: {
                                        let label: String = {
                                            if player.sleepAtEndOfVideo { return "End" }
                                            if let m = player.sleepRemainingMinutes { return "\(m)m" }
                                            return "Sleep"
                                        }()
                                        actionPillLabel(
                                            title: label,
                                            icon: "moon.fill",
                                            active: player.sleepRemainingMinutes != nil || player.sleepAtEndOfVideo,
                                            theme: theme
                                        )
                                    }

                                    if let item = item {
                                        FilterChip(
                                            title: item.favorite ? "Saved" : "Favorite",
                                            icon: item.favorite ? "star.fill" : "star",
                                            selected: item.favorite
                                        ) {
                                            store.toggleFavorite(item)
                                        }

                                        FilterChip(title: "Details", icon: "slider.horizontal.3", selected: false) {
                                            showDetailSheet = true
                                        }
                                    }
                                }
                                .padding(.horizontal, 16)
                            }

                            // Subtle underline tabs
                            HStack(spacing: 0) {
                                tabButton("Chapters", index: 0, count: item?.chapters.count ?? 0, theme: theme)
                                tabButton("Bookmarks", index: 1, count: item?.bookmarks.count ?? 0, theme: theme)
                                tabButton("Notes", index: 2, count: 0, theme: theme)
                            }
                            .overlay(
                                Rectangle()
                                    .fill(theme.border)
                                    .frame(height: 1),
                                alignment: .bottom
                            )
                            .padding(.top, 2)

                            if let item = item {
                                sectionContent(item: item, theme: theme)
                                    .padding(.horizontal, 16)
                                    .padding(.bottom, 28)
                            }
                        }
                    }
                    .background(theme.background)
                }
            }
            .offset(y: max(0, dragOffset))
            .opacity(dragOffset > 0 ? max(0.55, 1.0 - Double(dragOffset / 450)) : 1.0)
            .background(theme.background.ignoresSafeArea())
        }
        .sheet(isPresented: $showDetailSheet) {
            if let item = item {
                ItemDetailSheet(itemId: item.id)
                    .environmentObject(store)
                    .preferredColorScheme(theme.isLight ? .light : .dark)
            }
        }
        .onAppear {
            if let item = item, loadedItemId != item.id {
                loadedItemId = item.id
                noteDraft = item.notes
            }
            player.refreshEmbeddedAudioTracks()
        }
        .onChange(of: player.currentItemId) { newId in
            if let newId = newId, let found = store.item(withId: newId), loadedItemId != newId {
                loadedItemId = newId
                noteDraft = found.notes
            }
        }
    }

    private var minimizeDragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                if value.translation.height > 0 {
                    dragOffset = value.translation.height
                }
            }
            .onEnded { value in
                if value.translation.height > 90 || value.predictedEndTranslation.height > 180 {
                    withAnimation(.easeOut(duration: 0.18)) {
                        dragOffset = 0
                        player.minimize()
                    }
                } else {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        dragOffset = 0
                    }
                }
            }
    }

    @ViewBuilder
    private func audioLanguageMenu(item: VaultItem, theme: ThemePalette) -> some View {
        let currentCode = item.audioLanguage.isEmpty ? store.settings.audioLanguage : item.audioLanguage
        Menu {
            if !player.embeddedAudioTracks.isEmpty {
                Section("Playing Audio Track") {
                    ForEach(player.embeddedAudioTracks) { track in
                        Button {
                            player.selectEmbeddedAudioTrack(id: track.id)
                        } label: {
                            HStack {
                                Text(track.displayName)
                                if track.isSelected {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            }

            if !item.videoId.isEmpty {
                Section("Re-download in Language") {
                    if !item.audioLanguages.isEmpty {
                        ForEach(item.audioLanguages) { lang in
                            Button {
                                store.redownloadInLanguage(item: item, languageCode: lang.code)
                            } label: {
                                HStack {
                                    Text(lang.label)
                                    if lang.code == currentCode {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } else {
                        ForEach(AudioLanguagePreset.allCases) { preset in
                            Button {
                                store.redownloadInLanguage(item: item, languageCode: preset.rawValue)
                            } label: {
                                Text(preset.label)
                            }
                        }
                    }

                    Button {
                        store.fetchAudioTracks(for: item)
                    } label: {
                        Label(
                            store.loadingAudioTracksForId == item.id ? "Loading Tracks…" : "Load Video's Available Languages",
                            systemImage: "arrow.clockwise"
                        )
                    }
                }
            }
        } label: {
            actionPillLabel(
                title: currentCode.isEmpty ? "Audio" : AudioLanguagePreset.labelFor(code: currentCode),
                icon: "globe",
                active: !currentCode.isEmpty && currentCode != "original",
                theme: theme
            )
        }
    }

    private func actionPillLabel(title: String, icon: String, active: Bool, theme: ThemePalette) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(active ? theme.text : theme.elevated)
        .foregroundColor(active ? theme.background : theme.text)
        .cornerRadius(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(theme.border, lineWidth: active ? 0 : 1)
        )
    }

    private func tabButton(_ title: String, index: Int, count: Int, theme: ThemePalette) -> some View {
        let active = selectedSection == index
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                selectedSection = index
            }
        } label: {
            VStack(spacing: 8) {
                Text(count > 0 ? "\(title) (\(count))" : title)
                    .font(.system(size: 13, weight: active ? .bold : .medium))
                    .foregroundColor(active ? theme.text : theme.muted)
                    .lineLimit(1)
                Rectangle()
                    .fill(active ? theme.accent : Color.clear)
                    .frame(height: 2)
                    .padding(.horizontal, 14)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func sectionContent(item: VaultItem, theme: ThemePalette) -> some View {
        if selectedSection == 0 {
            if item.chapters.isEmpty {
                Text("No chapters available for this video.")
                    .font(.subheadline)
                    .foregroundColor(theme.muted)
                    .padding(.top, 8)
            } else {
                VStack(spacing: 6) {
                    ForEach(item.chapters) { ch in
                        Button {
                            player.seek(to: Double(ch.at))
                        } label: {
                            HStack {
                                Text(Formatters.duration(ch.at))
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(theme.accent)
                                    .frame(width: 56, alignment: .leading)
                                Text(ch.label)
                                    .font(.system(size: 14))
                                    .foregroundColor(theme.text)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(12)
                            .background(theme.surface)
                            .cornerRadius(10)
                        }
                    }
                }
            }
        } else if selectedSection == 1 {
            if item.bookmarks.isEmpty {
                Text("Tap Bookmark above to save timestamps.")
                    .font(.subheadline)
                    .foregroundColor(theme.muted)
                    .padding(.top, 8)
            } else {
                VStack(spacing: 6) {
                    ForEach(item.bookmarks) { bm in
                        HStack {
                            Button {
                                player.seek(to: Double(bm.at))
                            } label: {
                                HStack {
                                    Text(Formatters.duration(bm.at))
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .foregroundColor(theme.accent)
                                        .frame(width: 56, alignment: .leading)
                                    Text(bm.label)
                                        .font(.system(size: 14))
                                        .foregroundColor(theme.text)
                                    Spacer()
                                }
                            }
                            Button {
                                let updated = item.bookmarks.filter { $0.id != bm.id }
                                store.edit(id: item.id, patch: ["bookmarks": updated.map { $0.toDict() }])
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 13))
                                    .foregroundColor(theme.muted)
                            }
                        }
                        .padding(12)
                        .background(theme.surface)
                        .cornerRadius(10)
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                TextEditor(text: $noteDraft)
                    .frame(minHeight: 140)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(theme.surface)
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(theme.border, lineWidth: 1)
                    )
                Button("Save Notes") {
                    store.edit(id: item.id, patch: ["notes": noteDraft])
                    store.showToast("Notes saved")
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(theme.accent)
                .foregroundColor(.white)
                .cornerRadius(18)
            }
        }
    }
}
