import SwiftUI

struct PlayerView: View {
    @EnvironmentObject var store: VaultStore
    @EnvironmentObject var player: PlayerManager

    @State private var isDragging = false
    @State private var dragPosition: Double = 0
    @State private var selectedSection = 0
    @State private var showDetailSheet = false
    @State private var noteDraft = ""
    @State private var loadedItemId = ""

    private let speeds: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0]

    var body: some View {
        let theme = store.theme
        let item = player.currentItem
        let displayTime = isDragging ? dragPosition : player.currentTime
        let total = max(1, player.duration)

        VStack(spacing: 0) {
            HStack {
                Button {
                    player.minimize()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(theme.text)
                        .frame(width: 36, height: 36)
                }

                Spacer()

                Text(item?.audio == true ? "Audio" : "Now Playing")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(theme.muted)

                Spacer()

                Button {
                    player.close()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(theme.muted)
                        .frame(width: 36, height: 36)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(theme.background)

            AVPlayerContainer(player: player.avPlayer)
                .aspectRatio(16 / 9, contentMode: .fit)
                .background(Color.black)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item?.title ?? "Untitled")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(theme.text)

                        if let item = item {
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
                            }
                        }
                    }

                    VStack(spacing: 4) {
                        Slider(
                            value: Binding(
                                get: { min(total, max(0, displayTime)) },
                                set: { dragPosition = $0 }
                            ),
                            in: 0...total,
                            onEditingChanged: { editing in
                                isDragging = editing
                                if !editing {
                                    player.seek(to: dragPosition)
                                }
                            }
                        )
                        .tint(theme.accent)

                        HStack {
                            Text(Formatters.duration(Int(displayTime)))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(theme.muted)
                            Spacer()
                            Text(Formatters.duration(Int(player.duration)))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(theme.muted)
                        }
                    }

                    HStack(spacing: 32) {
                        Button { player.skip(by: -10) } label: {
                            Image(systemName: "gobackward.10")
                                .font(.system(size: 26))
                                .foregroundColor(theme.text)
                        }

                        Button { player.togglePlayPause() } label: {
                            Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 56))
                                .foregroundColor(theme.accent)
                        }

                        Button { player.skip(by: 10) } label: {
                            Image(systemName: "goforward.10")
                                .font(.system(size: 26))
                                .foregroundColor(theme.text)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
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
                                Label(String(format: "%g×", player.rate), systemImage: "speedometer")
                                    .font(.system(size: 13, weight: .semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(theme.elevated)
                                    .foregroundColor(theme.text)
                                    .cornerRadius(18)
                            }

                            FilterChip(
                                title: "Repeat",
                                icon: "repeat",
                                selected: player.repeatEnabled
                            ) {
                                player.repeatEnabled.toggle()
                            }

                            FilterChip(
                                title: player.loopA == nil ? "A–B" : (player.loopB == nil ? "Set B" : "Looping"),
                                icon: "repeat.1",
                                selected: player.loopB != nil
                            ) {
                                player.setLoopPoint()
                            }

                            FilterChip(title: "Bookmark", icon: "bookmark.fill", selected: false) {
                                player.addBookmark()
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
                                Label(label, systemImage: "moon.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(player.sleepRemainingMinutes != nil || player.sleepAtEndOfVideo ? theme.text : theme.elevated)
                                    .foregroundColor(player.sleepRemainingMinutes != nil || player.sleepAtEndOfVideo ? theme.background : theme.text)
                                    .cornerRadius(18)
                            }

                            if let item = item {
                                FilterChip(title: "Details", icon: "slider.horizontal.3", selected: false) {
                                    showDetailSheet = true
                                }
                                FilterChip(
                                    title: item.favorite ? "Saved" : "Favorite",
                                    icon: item.favorite ? "star.fill" : "star",
                                    selected: item.favorite
                                ) {
                                    store.toggleFavorite(item)
                                }
                            }
                        }
                    }

                    Picker("Section", selection: $selectedSection) {
                        Text("Chapters").tag(0)
                        Text("Bookmarks").tag(1)
                        Text("Notes").tag(2)
                    }
                    .pickerStyle(.segmented)

                    if let item = item {
                        if selectedSection == 0 {
                            if item.chapters.isEmpty {
                                Text("No chapters available for this video.")
                                    .font(.subheadline)
                                    .foregroundColor(theme.muted)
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
                                            .padding(10)
                                            .background(theme.surface)
                                            .cornerRadius(8)
                                        }
                                    }
                                }
                            }
                        } else if selectedSection == 1 {
                            if item.bookmarks.isEmpty {
                                Text("Tap Bookmark above to save timestamps.")
                                    .font(.subheadline)
                                    .foregroundColor(theme.muted)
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
                                        .padding(10)
                                        .background(theme.surface)
                                        .cornerRadius(8)
                                    }
                                }
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                TextEditor(text: $noteDraft)
                                    .frame(minHeight: 120)
                                    .scrollContentBackground(.hidden)
                                    .padding(6)
                                    .background(theme.surface)
                                    .cornerRadius(10)
                                Button("Save Notes") {
                                    store.edit(id: item.id, patch: ["notes": noteDraft])
                                    store.showToast("Notes saved")
                                }
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(theme.accent)
                                .foregroundColor(.white)
                                .cornerRadius(16)
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(theme.background.ignoresSafeArea())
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
        }
    }
}
