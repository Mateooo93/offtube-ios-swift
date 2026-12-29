// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
import AVFoundation
import AVKit
import SwiftUI

@MainActor
final class PlayerManager: ObservableObject {
    @Published var currentItemId: String?
    @Published var isExpanded: Bool = false
    @Published var isPlaying: Bool = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var rate: Float = 1.0
    @Published var repeatEnabled: Bool = false
    @Published var loopA: Double?
    @Published var loopB: Double?
    @Published var sleepRemainingMinutes: Int?
    @Published var sleepAtEndOfVideo: Bool = false
    @Published var embeddedAudioTracks: [EmbeddedAudioTrack] = []
    @Published var avPlayer: AVPlayer?

    private weak var store: VaultStore?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var sleepTimer: Timer?
    private var lastSavedSec: Int = 0

    var currentItem: VaultItem? {
        guard let id = currentItemId else { return nil }
        return store?.item(withId: id)
    }

    var isVisible: Bool {
        currentItemId != nil
    }

    func attach(store: VaultStore) {
        self.store = store
    }

    func start(itemId: String, filePath: String, resumeAt: Double) {
        saveProgress(force: true)
        tearDownPlayer()

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])
        try? session.setActive(true)

        let item = AVPlayerItem(url: URL(fileURLWithPath: filePath))
        let player = AVPlayer(playerItem: item)
        player.defaultRate = rate

        self.currentItemId = itemId
        self.avPlayer = player
        self.isExpanded = true
        self.loopA = nil
        self.loopB = nil
        self.lastSavedSec = Int(resumeAt)
        self.currentTime = resumeAt
        self.duration = Double(store?.item(withId: itemId)?.duration ?? 0)

        if resumeAt > 0 {
            player.seek(to: CMTimeMakeWithSeconds(resumeAt, preferredTimescale: 600))
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleEnded()
            }
        }

        let interval = CMTimeMakeWithSeconds(0.5, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }

        player.play()
        self.isPlaying = true
        self.refreshEmbeddedAudioTracks()
    }

    func refreshEmbeddedAudioTracks() {
        guard let playerItem = avPlayer?.currentItem else {
            embeddedAudioTracks = []
            return
        }
        let asset = playerItem.asset
        Task { [weak self] in
            guard let group = try? await asset.loadMediaSelectionGroup(for: .audible) else {
                await MainActor.run { self?.embeddedAudioTracks = [] }
                return
            }
            let selected = playerItem.currentMediaSelection.selectedMediaOption(in: group)
            let tracks = group.options.enumerated().map { idx, opt in
                let code = opt.locale?.language.languageCode?.identifier ?? opt.extendedLanguageTag ?? ""
                let name = opt.displayName.isEmpty
                    ? (code.isEmpty ? "Track \(idx + 1)" : AudioLanguagePreset.labelFor(code: code))
                    : opt.displayName
                return EmbeddedAudioTrack(
                    id: "\(idx)-\(name)",
                    displayName: name,
                    languageCode: code,
                    isSelected: opt == selected
                )
            }
            await MainActor.run { self?.embeddedAudioTracks = tracks }
        }
    }

    func selectEmbeddedAudioTrack(id: String) {
        guard let playerItem = avPlayer?.currentItem else { return }
        let asset = playerItem.asset
        Task { [weak self] in
            guard let group = try? await asset.loadMediaSelectionGroup(for: .audible) else { return }
            let targetIndex = Int(id.split(separator: "-").first ?? "") ?? -1
            guard targetIndex >= 0, targetIndex < group.options.count else { return }
            let option = group.options[targetIndex]
            await MainActor.run {
                playerItem.select(option, in: group)
                self?.refreshEmbeddedAudioTracks()
                self?.store?.showToast("Audio: \(option.displayName)")
            }
        }
    }

    func togglePlayPause() {
        guard let player = avPlayer else { return }
        if player.rate != 0 {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            player.rate = rate
            isPlaying = true
        }
        saveProgress(force: true)
    }

    func seek(to seconds: Double) {
        guard let player = avPlayer else { return }
        let clamped = max(0, duration > 0 ? min(duration, seconds) : seconds)
        currentTime = clamped
        player.seek(
            to: CMTimeMakeWithSeconds(clamped, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
    }

    func skip(by delta: Double) {
        seek(to: currentTime + delta)
    }

    func setSpeed(_ newRate: Float) {
        rate = newRate
        avPlayer?.defaultRate = newRate
        if let player = avPlayer, player.rate != 0 {
            player.rate = newRate
        }
    }

    func setLoopPoint() {
        if loopA == nil {
            loopA = currentTime
            store?.showToast("Loop start set at \(Formatters.duration(Int(currentTime)))")
        } else if loopB == nil {
            let start = loopA ?? 0
            if currentTime > start + 1 {
                loopB = currentTime
                store?.showToast("A–B loop active")
            } else {
                loopA = currentTime
                store?.showToast("Loop start moved")
            }
        } else {
            loopA = nil
            loopB = nil
            store?.showToast("A–B loop cleared")
        }
    }

    func setSleepTimer(minutes: Int?) {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepAtEndOfVideo = false
        sleepRemainingMinutes = minutes
        guard let mins = minutes, mins > 0 else { return }
        store?.showToast("Sleep timer: \(mins) min")
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, let rem = self.sleepRemainingMinutes else { return }
                if rem <= 1 {
                    self.sleepRemainingMinutes = nil
                    self.sleepTimer?.invalidate()
                    self.sleepTimer = nil
                    self.avPlayer?.pause()
                    self.isPlaying = false
                    self.saveProgress(force: true)
                    self.store?.showToast("Sleep timer paused playback")
                } else {
                    self.sleepRemainingMinutes = rem - 1
                }
            }
        }
    }

    func setSleepEndOfVideo(_ enabled: Bool) {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepRemainingMinutes = nil
        sleepAtEndOfVideo = enabled
        if enabled {
            store?.showToast("Will pause at end of video")
        }
    }

    func addBookmark(label: String = "") {
        guard let item = currentItem else { return }
        let at = Int(currentTime)
        let title = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let bookmark = Bookmark(at: at, label: title.isEmpty ? "At \(Formatters.duration(at))" : title)
        var updated = item.bookmarks
        updated.append(bookmark)
        updated.sort { $0.at < $1.at }
        store?.edit(id: item.id, patch: ["bookmarks": updated.map { $0.toDict() }])
        store?.showToast("Bookmarked \(Formatters.duration(at))")
    }

    func minimize() {
        isExpanded = false
    }

    func expand() {
        if currentItemId != nil {
            isExpanded = true
        }
    }

    func close() {
        saveProgress(force: true)
        tearDownPlayer()
        currentItemId = nil
        isExpanded = false
        isPlaying = false
        currentTime = 0
        duration = 0
        loopA = nil
        loopB = nil
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepRemainingMinutes = nil
        sleepAtEndOfVideo = false
        embeddedAudioTracks = []
    }

    func saveProgress(force: Bool) {
        guard let id = currentItemId, let player = avPlayer else { return }
        let pos = CMTimeGetSeconds(player.currentTime())
        let dur = CMTimeGetSeconds(player.currentItem?.duration ?? .invalid)
        guard pos.isFinite, dur.isFinite, dur > 0 else { return }
        let sec = Int(pos)
        if force || (player.rate != 0 && (sec >= lastSavedSec + 4 || sec < lastSavedSec)) {
            lastSavedSec = sec
            store?.saveProgress(id: id, at: sec, duration: Int(dur), ended: false)
        }
    }

    private func tick() {
        guard let player = avPlayer else { return }
        if player.currentItem?.status == .failed {
            let reason = player.currentItem?.error?.localizedDescription ?? "Unsupported media format."
            store?.showToast(reason)
            close()
            return
        }
        let pos = CMTimeGetSeconds(player.currentTime())
        let dur = CMTimeGetSeconds(player.currentItem?.duration ?? .invalid)
        if pos.isFinite { currentTime = max(0, pos) }
        if dur.isFinite && dur > 0 { duration = dur }
        isPlaying = player.rate != 0

        if let a = loopA, let b = loopB, currentTime >= b {
            seek(to: a)
            return
        }
        saveProgress(force: false)
    }

    private func handleEnded() {
        if repeatEnabled && !sleepAtEndOfVideo {
            seek(to: 0)
            avPlayer?.play()
            avPlayer?.rate = rate
            isPlaying = true
            return
        }
        if let id = currentItemId {
            store?.saveProgress(id: id, at: 0, duration: Int(duration), ended: true)
        }
        if sleepAtEndOfVideo {
            sleepAtEndOfVideo = false
            store?.showToast("Sleep timer paused at end of video")
        }
        isPlaying = false
    }

    private func tearDownPlayer() {
        if let obs = timeObserver, let player = avPlayer {
            player.removeTimeObserver(obs)
            timeObserver = nil
        }
        if let end = endObserver {
            NotificationCenter.default.removeObserver(end)
            endObserver = nil
        }
        avPlayer?.pause()
        avPlayer = nil
    }
}

struct AVPlayerContainer: UIViewControllerRepresentable {
    let player: AVPlayer?

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.showsPlaybackControls = true
        controller.videoGravity = .resizeAspect
        controller.allowsPictureInPicturePlayback = true
        controller.player = player
        return controller
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        if uiViewController.player !== player {
            uiViewController.player = player
        }
    }
}
