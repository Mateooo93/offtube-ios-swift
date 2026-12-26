import AVFoundation
import Foundation
import SwiftUI
import UIKit

@MainActor
final class VaultStore: ObservableObject {
    @Published var items: [VaultItem] = []
    @Published var jobs: [DownloadJob] = []
    @Published var settings: AppSettings = AppSettings()
    @Published var searchResults: [SearchResult] = []
    @Published var searchKind: String = ""
    @Published var searchTitle: String = ""
    @Published var searchChannelURL: String = ""
    @Published var searchError: String = ""
    @Published var isSearching: Bool = false
    @Published var isReady: Bool = false
    @Published var failureMessage: String?
    @Published var toastMessage: String?
    @Published var selectedTab: AppTab = .library
    @Published var playlistImport: PlaylistImportContext?
    @Published var safariDestination: SafariDestination?
    @Published var pendingPlaylistOpenFromPlaylists: Bool = false

    private let mediaQueue = OperationQueue()
    private var toastTask: Task<Void, Never>?
    private weak var player: PlayerManager?
    private var started = false
    private let thumbCache = NSCache<NSString, UIImage>()

    let vaultMediaDir: URL

    var theme: ThemePalette {
        ThemePalette.named(settings.theme)
    }

    var activeDownloadCount: Int {
        jobs.filter { $0.isActive }.count
    }

    var totalStorageBytes: Int64 {
        items.reduce(0) { $0 + $1.size }
    }

    var videoStorageBytes: Int64 {
        items.filter { !$0.audio }.reduce(0) { $0 + $1.size }
    }

    var audioStorageBytes: Int64 {
        items.filter { $0.audio }.reduce(0) { $0 + $1.size }
    }

    init() {
        mediaQueue.maxConcurrentOperationCount = 2
        let home = URL(fileURLWithPath: NSHomeDirectory())
        self.vaultMediaDir = home
            .appendingPathComponent("Library")
            .appendingPathComponent("Application Support")
            .appendingPathComponent("OffTube")
            .appendingPathComponent("Media")
    }

    func attach(player: PlayerManager) {
        self.player = player
    }

    func start() {
        guard !started else { return }
        started = true
        PythonBridge.shared().start { [weak self] event in
            Task { @MainActor in
                self?.handle(event: event)
            }
        }
    }

    func send(_ command: [String: Any]) {
        PythonBridge.shared().sendCommand(command)
    }

    func showToast(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        toastMessage = trimmed
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }

    func thumbnail(for itemId: String) -> UIImage? {
        if let cached = thumbCache.object(forKey: itemId as NSString) {
            return cached
        }
        let url = vaultMediaDir.appendingPathComponent("\(itemId).jpg")
        guard let img = UIImage(contentsOfFile: url.path) else { return nil }
        thumbCache.setObject(img, forKey: itemId as NSString)
        return img
    }

    func item(withId id: String) -> VaultItem? {
        items.first { $0.id == id }
    }

    // MARK: - Commands

    func play(item: VaultItem, startAt: Int? = nil) {
        var cmd: [String: Any] = ["op": "play", "id": item.id]
        if let startAt = startAt {
            cmd["start"] = startAt
        }
        send(cmd)
    }

    func saveProgress(id: String, at: Int, duration: Int, ended: Bool) {
        send([
            "op": "progress",
            "id": id,
            "at": max(0, at),
            "duration": max(0, duration),
            "ended": ended,
        ])
    }

    func edit(id: String, patch: [String: Any]) {
        send(["op": "edit", "id": id, "patch": patch])
    }

    func toggleFavorite(_ item: VaultItem) {
        edit(id: item.id, patch: ["favorite": !item.favorite])
    }

    func toggleLater(_ item: VaultItem) {
        edit(id: item.id, patch: ["later": !item.later])
    }

    func toggleWatched(_ item: VaultItem) {
        edit(id: item.id, patch: ["watched": !item.watched])
    }

    func delete(item: VaultItem) {
        if player?.currentItemId == item.id {
            player?.close()
        }
        thumbCache.removeObject(forKey: item.id as NSString)
        send(["op": "delete", "id": item.id])
    }

    func exportAudio(item: VaultItem) {
        send(["op": "export", "id": item.id, "audio": true, "start": 0, "end": item.duration])
    }

    func exportClip(item: VaultItem, start: Int, end: Int) {
        send(["op": "export", "id": item.id, "audio": false, "start": start, "end": end])
    }

    func importFiles(urls: [URL]) {
        guard !urls.isEmpty else { return }
        showToast("Importing into your vault…")
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped { url.stopAccessingSecurityScopedResource() }
            }
            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString + "_" + url.lastPathComponent)
            do {
                try? FileManager.default.removeItem(at: tmp)
                try FileManager.default.copyItem(at: url, to: tmp)
                send(["op": "_import", "path": tmp.path])
            } catch {
                showToast("Could not import \(url.lastPathComponent)")
            }
        }
    }

    func search(_ query: String, autoOpenPlaylist: Bool = false) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if settings.offline {
            showToast("Turn off Offline Mode in Settings first.")
            return
        }
        pendingPlaylistOpenFromPlaylists = autoOpenPlaylist
        isSearching = true
        searchError = ""
        searchResults = []
        send(["op": "search", "query": trimmed])
    }

    func watchOnline(videoId: String) {
        send(["op": "watch", "video": videoId])
    }

    func enqueueDownloads(rows: [SearchResult], quality: String, playlist: String) {
        guard !rows.isEmpty else { return }
        send([
            "op": "download",
            "rows": rows.map { $0.toPayload() },
            "quality": quality,
            "playlist": playlist,
        ])
    }

    func pauseJob(_ id: String) { send(["op": "pause", "id": id]) }
    func retryJob(_ id: String) { send(["op": "retry", "id": id]) }
    func cancelJob(_ id: String) { send(["op": "cancel", "id": id]) }
    func pauseAllJobs() { send(["op": "pauseAll"]) }
    func resumeAllJobs() { send(["op": "resumeAll"]) }
    func retryAllJobs() { send(["op": "retryAll"]) }
    func cancelAllJobs() { send(["op": "cancelAll"]) }
    func clearErrorJobs() { send(["op": "clearErrors"]) }

    func createList(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        send(["op": "list", "name": trimmed])
    }

    func renameList(old: String, new: String) {
        let trimmed = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        send(["op": "list", "name": old, "rename": trimmed])
    }

    func deleteList(_ name: String) {
        send(["op": "list", "name": name, "remove": true])
    }

    func toggleChannel(url: String, name: String, remove: Bool) {
        var cmd: [String: Any] = ["op": "channel", "url": url, "name": name]
        if remove { cmd["remove"] = true }
        send(cmd)
    }

    func updateSettings(
        theme: String? = nil,
        offline: Bool? = nil,
        defaultQuality: String? = nil,
        maxConcurrent: Int? = nil
    ) {
        var cmd: [String: Any] = ["op": "settings"]
        if let theme = theme { cmd["theme"] = theme }
        if let offline = offline { cmd["offline"] = offline }
        if let defaultQuality = defaultQuality { cmd["defaultQuality"] = defaultQuality }
        if let maxConcurrent = maxConcurrent { cmd["maxConcurrent"] = maxConcurrent }
        send(cmd)
    }

    func clearHistory() { send(["op": "clearHistory"]) }
    func cleanupWatched() { send(["op": "cleanupWatched"]) }

    // MARK: - Event Handling

    private func handle(event: [String: Any]) {
        guard let name = event["event"] as? String else { return }
        switch name {
        case "state":
            isReady = true
            if let rawItems = event["items"] as? [[String: Any]] {
                self.items = rawItems.compactMap(VaultItem.init(dict:))
            }
            if let rawSettings = event["settings"] as? [String: Any] {
                self.settings = AppSettings(dict: rawSettings)
            }
            if let rawJobs = event["jobs"] as? [[String: Any]] {
                self.jobs = rawJobs.compactMap(DownloadJob.init(dict:))
            }
        case "jobs":
            if let rawJobs = event["jobs"] as? [[String: Any]] {
                self.jobs = rawJobs.compactMap(DownloadJob.init(dict:))
            }
        case "progress":
            guard let id = event["id"] as? String else { return }
            if let idx = jobs.firstIndex(where: { $0.id == id }) {
                jobs[idx].percent = (event["percent"] as? NSNumber)?.intValue ?? jobs[idx].percent
                jobs[idx].speed = (event["speed"] as? NSNumber)?.int64Value ?? jobs[idx].speed
                jobs[idx].eta = (event["eta"] as? NSNumber)?.intValue ?? jobs[idx].eta
            }
        case "results":
            isSearching = false
            searchError = (event["error"] as? String) ?? ""
            searchKind = (event["kind"] as? String) ?? ""
            searchTitle = (event["title"] as? String) ?? ""
            searchChannelURL = (event["channel"] as? String) ?? ""
            let raw = (event["items"] as? [[String: Any]]) ?? []
            searchResults = raw.compactMap(SearchResult.init(dict:))

            if !searchError.isEmpty {
                showToast(searchError)
            } else if searchKind == "playlist" && !searchResults.isEmpty {
                let title = searchTitle.isEmpty ? "YouTube Playlist" : searchTitle
                playlistImport = PlaylistImportContext(title: title, items: searchResults)
            } else if pendingPlaylistOpenFromPlaylists && !searchResults.isEmpty {
                let title = searchTitle.isEmpty ? "Selection" : searchTitle
                playlistImport = PlaylistImportContext(title: title, items: searchResults)
            }
            pendingPlaylistOpenFromPlaylists = false
        case "play":
            guard
                let path = event["path"] as? String,
                let id = event["id"] as? String
            else { return }
            let resume = (event["resume"] as? NSNumber)?.doubleValue ?? 0
            player?.start(itemId: id, filePath: path, resumeAt: resume)
        case "probe":
            mediaQueue.addOperation { [weak self] in
                self?.runProbe(event)
            }
        case "join":
            mediaQueue.addOperation { [weak self] in
                self?.runJoin(event)
            }
        case "export":
            mediaQueue.addOperation { [weak self] in
                self?.runExport(event)
            }
        case "probed":
            if let id = event["id"] as? String,
               let duration = (event["duration"] as? NSNumber)?.intValue,
               let idx = items.firstIndex(where: { $0.id == id }) {
                items[idx].duration = duration
            }
            if let id = event["id"] as? String {
                thumbCache.removeObject(forKey: id as NSString)
            }
        case "browser":
            if let raw = event["url"] as? String, let url = URL(string: raw) {
                safariDestination = SafariDestination(url: url)
            }
        case "notice":
            if let text = event["text"] as? String {
                showToast(text)
            }
        case "failure":
            if let text = event["text"] as? String {
                failureMessage = text
            }
        default:
            break
        }
    }

    // MARK: - Native AVFoundation Operations

    private nonisolated func runProbe(_ message: [String: Any]) {
        guard
            let id = message["id"] as? String,
            let path = message["path"] as? String,
            let thumb = message["thumb"] as? String
        else { return }

        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let durationSeconds = CMTimeGetSeconds(asset.duration)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 360)

        let targetTime = CMTimeMakeWithSeconds(
            durationSeconds.isFinite ? min(durationSeconds * 0.1, 8.0) : 0,
            preferredTimescale: 600
        )
        if let cgImage = try? generator.copyCGImage(at: targetTime, actualTime: nil),
           let data = UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.80) {
            try? data.write(to: URL(fileURLWithPath: thumb), options: .atomic)
        }

        let safeDuration = durationSeconds.isFinite && durationSeconds > 0 ? Int(durationSeconds) : 0
        PythonBridge.shared().sendCommand([
            "op": "_probed",
            "id": id,
            "duration": safeDuration,
        ])
    }

    private nonisolated func runJoin(_ message: [String: Any]) {
        guard
            let id = message["id"] as? String,
            let videoPath = message["video"] as? String,
            let audioPath = message["audio"] as? String,
            let outputPath = message["output"] as? String
        else { return }

        let composition = AVMutableComposition()
        let sources: [(String, AVMediaType)] = [
            (videoPath, .video),
            (audioPath, .audio),
        ]

        for (path, type) in sources {
            let asset = AVURLAsset(url: URL(fileURLWithPath: path))
            guard
                let track = asset.tracks(withMediaType: type).first,
                let dest = composition.addMutableTrack(
                    withMediaType: type,
                    preferredTrackID: kCMPersistentTrackID_Invalid
                )
            else {
                PythonBridge.shared().sendCommand([
                    "op": "_joined",
                    "id": id,
                    "error": "iOS could not read both tracks. Try another quality.",
                ])
                return
            }
            do {
                try dest.insertTimeRange(track.timeRange, of: track, at: .zero)
            } catch {
                PythonBridge.shared().sendCommand([
                    "op": "_joined",
                    "id": id,
                    "error": error.localizedDescription,
                ])
                return
            }
        }

        guard let exporter = AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetPassthrough
        ) else {
            PythonBridge.shared().sendCommand([
                "op": "_joined",
                "id": id,
                "error": "Could not set up MP4 export.",
            ])
            return
        }

        let outURL = URL(fileURLWithPath: outputPath)
        try? FileManager.default.removeItem(at: outURL)
        exporter.outputURL = outURL
        exporter.outputFileType = .mp4

        exporter.exportAsynchronously {
            let failure = exporter.status == .completed
                ? ""
                : (exporter.error?.localizedDescription ?? "Could not combine tracks.")
            PythonBridge.shared().sendCommand([
                "op": "_joined",
                "id": id,
                "error": failure,
            ])
        }
    }

    private nonisolated func runExport(_ message: [String: Any]) {
        guard
            let id = message["id"] as? String,
            let path = message["path"] as? String,
            let outputPath = message["output"] as? String
        else { return }
        let audio = (message["audio"] as? Bool) ?? false

        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        guard let exporter = AVAssetExportSession(
            asset: asset,
            presetName: audio ? AVAssetExportPresetAppleM4A : AVAssetExportPresetPassthrough
        ) else {
            PythonBridge.shared().sendCommand([
                "op": "_exported",
                "id": id,
                "error": "This file cannot be exported.",
            ])
            return
        }

        let outURL = URL(fileURLWithPath: outputPath)
        try? FileManager.default.removeItem(at: outURL)
        exporter.outputURL = outURL
        exporter.outputFileType = audio ? .m4a : .mp4

        if !audio {
            let start = (message["start"] as? NSNumber)?.doubleValue ?? 0
            let end = (message["end"] as? NSNumber)?.doubleValue ?? 0
            exporter.timeRange = CMTimeRange(
                start: CMTimeMakeWithSeconds(start, preferredTimescale: 600),
                duration: CMTimeMakeWithSeconds(max(0.1, end - start), preferredTimescale: 600)
            )
        }

        exporter.exportAsynchronously {
            let failure = exporter.status == .completed
                ? ""
                : (exporter.error?.localizedDescription ?? "Export failed.")
            PythonBridge.shared().sendCommand([
                "op": "_exported",
                "id": id,
                "error": failure,
            ])
        }
    }
}
