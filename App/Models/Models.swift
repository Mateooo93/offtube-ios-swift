// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
import SwiftUI

struct Bookmark: Identifiable, Hashable, Codable {
    var id: String { "\(at)-\(label)" }
    var at: Int
    var label: String

    func toDict() -> [String: Any] {
        ["at": at, "label": label]
    }
}

struct Chapter: Identifiable, Hashable, Codable {
    var id: String { "\(at)-\(label)" }
    var at: Int
    var label: String
}

struct AudioLanguageOption: Identifiable, Hashable, Codable {
    var id: String { code }
    let code: String
    let label: String
    let isOriginal: Bool
}

struct EmbeddedAudioTrack: Identifiable, Hashable {
    let id: String
    let displayName: String
    let languageCode: String
    let isSelected: Bool
}

struct VaultItem: Identifiable, Hashable {
    let id: String
    var title: String
    var channel: String
    var notes: String
    var tags: String
    var uploadDate: String
    var resume: Int
    var duration: Int
    var views: Int
    var size: Int64
    var name: String
    var audio: Bool
    var favorite: Bool
    var later: Bool
    var watched: Bool
    var lists: [String]
    var added: Double
    var played: Double
    var videoId: String
    var audioLanguage: String
    var audioLanguages: [AudioLanguageOption]
    var bookmarks: [Bookmark]
    var chapters: [Chapter]

    var progressFraction: Double {
        guard duration > 0, resume > 0 else { return 0 }
        return min(1.0, max(0.0, Double(resume) / Double(duration)))
    }

    init?(dict: [String: Any]) {
        guard let id = dict["id"] as? String, !id.isEmpty else { return nil }
        self.id = id
        self.title = (dict["title"] as? String) ?? "Untitled"
        self.channel = (dict["channel"] as? String) ?? ""
        self.notes = (dict["notes"] as? String) ?? ""
        self.tags = (dict["tags"] as? String) ?? ""
        self.uploadDate = (dict["uploadDate"] as? String) ?? ""
        self.resume = (dict["resume"] as? NSNumber)?.intValue ?? 0
        self.duration = (dict["duration"] as? NSNumber)?.intValue ?? 0
        self.views = (dict["views"] as? NSNumber)?.intValue ?? 0
        self.size = (dict["size"] as? NSNumber)?.int64Value ?? 0
        self.name = (dict["name"] as? String) ?? ""
        self.audio = (dict["audio"] as? Bool) ?? false
        self.favorite = (dict["favorite"] as? Bool) ?? false
        self.later = (dict["later"] as? Bool) ?? false
        self.watched = (dict["watched"] as? Bool) ?? false
        self.lists = (dict["lists"] as? [String]) ?? []
        self.added = (dict["added"] as? NSNumber)?.doubleValue ?? 0
        self.played = (dict["played"] as? NSNumber)?.doubleValue ?? 0
        self.videoId = (dict["videoId"] as? String) ?? ""
        self.audioLanguage = (dict["audioLanguage"] as? String) ?? ""

        let rawLangs = (dict["audioLanguages"] as? [[String: Any]]) ?? []
        self.audioLanguages = rawLangs.compactMap { row in
            guard let code = row["code"] as? String, !code.isEmpty else { return nil }
            let label = (row["label"] as? String) ?? code
            let isOrig = (row["isOriginal"] as? Bool) ?? false
            return AudioLanguageOption(code: code, label: label, isOriginal: isOrig)
        }

        let rawBookmarks = (dict["bookmarks"] as? [[String: Any]]) ?? []
        self.bookmarks = rawBookmarks.compactMap { row in
            guard let at = (row["at"] as? NSNumber)?.intValue else { return nil }
            let label = (row["label"] as? String) ?? "Bookmark"
            return Bookmark(at: at, label: label)
        }

        let rawChapters = (dict["chapters"] as? [[String: Any]]) ?? []
        self.chapters = rawChapters.compactMap { row in
            guard let at = (row["at"] as? NSNumber)?.intValue else { return nil }
            let label = (row["label"] as? String) ?? ""
            return Chapter(at: at, label: label)
        }
    }
}

struct DownloadJob: Identifiable, Hashable {
    let id: String
    var title: String
    var channel: String
    var quality: String
    var status: String
    var percent: Int
    var speed: Int64
    var eta: Int
    var playlist: String
    var error: String
    var audioLang: String
    var duration: Int
    var views: Int
    var uploadDate: String
    var video: String
    var direct: String

    var isActive: Bool {
        status == "saving" || status == "joining" || status == "queued"
    }

    init?(dict: [String: Any]) {
        guard let id = dict["id"] as? String, !id.isEmpty else { return nil }
        self.id = id
        self.title = (dict["title"] as? String) ?? "Untitled"
        self.channel = (dict["channel"] as? String) ?? ""
        self.quality = (dict["quality"] as? String) ?? "720"
        self.status = (dict["status"] as? String) ?? "queued"
        self.percent = (dict["percent"] as? NSNumber)?.intValue ?? 0
        self.speed = (dict["speed"] as? NSNumber)?.int64Value ?? 0
        self.eta = (dict["eta"] as? NSNumber)?.intValue ?? 0
        self.playlist = (dict["playlist"] as? String) ?? ""
        self.error = (dict["error"] as? String) ?? ""
        self.audioLang = (dict["audioLang"] as? String) ?? "original"
        self.duration = (dict["duration"] as? NSNumber)?.intValue ?? 0
        self.views = (dict["views"] as? NSNumber)?.intValue ?? 0
        self.uploadDate = (dict["uploadDate"] as? String) ?? ""
        self.video = (dict["video"] as? String) ?? ""
        self.direct = (dict["direct"] as? String) ?? ""
    }
}

struct SearchResult: Identifiable, Hashable {
    var id: String { video.isEmpty ? (direct.isEmpty ? title : direct) : video }
    let video: String
    let direct: String
    let title: String
    let channel: String
    let channelId: String
    let duration: Int
    let views: Int
    let uploadDate: String

    var thumbnailURL: URL? {
        guard !video.isEmpty else { return nil }
        return URL(string: "https://i.ytimg.com/vi/\(video)/hqdefault.jpg")
    }

    init?(dict: [String: Any]) {
        let video = (dict["video"] as? String) ?? ""
        let direct = (dict["direct"] as? String) ?? ""
        guard !video.isEmpty || !direct.isEmpty else { return nil }
        self.video = video
        self.direct = direct
        self.title = (dict["title"] as? String) ?? (video.isEmpty ? direct : video)
        self.channel = (dict["channel"] as? String) ?? ""
        self.channelId = (dict["channelId"] as? String) ?? ""
        self.duration = (dict["duration"] as? NSNumber)?.intValue ?? 0
        self.views = (dict["views"] as? NSNumber)?.intValue ?? 0
        self.uploadDate = (dict["uploadDate"] as? String) ?? ""
    }

    func toPayload() -> [String: Any] {
        var row: [String: Any] = [
            "title": title,
            "channel": channel,
            "duration": duration,
            "views": views,
            "uploadDate": uploadDate,
        ]
        if !direct.isEmpty {
            row["direct"] = direct
        } else {
            row["video"] = video
        }
        return row
    }
}

struct AppSettings {
    var offline: Bool = false
    var theme: String = "obsidian"
    var lists: [String] = []
    var channels: [String: String] = [:]
    var defaultQuality: String = "720"
    var audioLanguage: String = "original"
    var maxConcurrent: Int = 2
    var history: [String] = []

    init() {}

    init(dict: [String: Any]) {
        self.offline = (dict["offline"] as? Bool) ?? false
        self.theme = (dict["theme"] as? String) ?? "obsidian"
        self.lists = (dict["lists"] as? [String]) ?? []
        self.channels = (dict["channels"] as? [String: String]) ?? [:]
        self.defaultQuality = (dict["defaultQuality"] as? String) ?? "720"
        self.audioLanguage = (dict["audioLanguage"] as? String) ?? "original"
        self.maxConcurrent = max(1, min(3, (dict["maxConcurrent"] as? NSNumber)?.intValue ?? 2))
        self.history = (dict["history"] as? [String]) ?? []
    }
}

enum AudioLanguagePreset: String, CaseIterable, Identifiable {
    case original = "original"
    case en = "en"
    case fr = "fr"
    case es = "es"
    case ar = "ar"
    case de = "de"
    case it = "it"
    case pt = "pt"
    case ja = "ja"
    case ko = "ko"
    case hi = "hi"
    case ru = "ru"
    case zh = "zh"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .original: return "Original (Recommended)"
        case .en: return "English"
        case .fr: return "French"
        case .es: return "Spanish"
        case .ar: return "Arabic"
        case .de: return "German"
        case .it: return "Italian"
        case .pt: return "Portuguese"
        case .ja: return "Japanese"
        case .ko: return "Korean"
        case .hi: return "Hindi"
        case .ru: return "Russian"
        case .zh: return "Chinese"
        }
    }

    var shortLabel: String {
        switch self {
        case .original: return "Original"
        default: return rawValue.uppercased()
        }
    }

    static func labelFor(code: String) -> String {
        let base = code.lowercased().split(separator: "-").first.map(String.init) ?? code.lowercased()
        if let match = AudioLanguagePreset(rawValue: base) {
            return match == .original ? "Original" : match.label
        }
        return base.isEmpty ? "Original" : base.uppercased()
    }
}

struct PlaylistImportContext: Identifiable {
    let id = UUID()
    let title: String
    let items: [SearchResult]
}

struct SafariDestination: Identifiable {
    let id = UUID()
    let url: URL
}

enum AppTab: Int, Hashable {
    case library = 0
    case playlists = 1
    case search = 2
    case downloads = 3
    case settings = 4
}

enum LibrarySort: String, CaseIterable, Identifiable {
    case recent = "Recent"
    case played = "Last Played"
    case title = "Title"
    case duration = "Duration"
    case size = "Size"
    case oldest = "Oldest"

    var id: String { rawValue }
}

enum VideoQuality: String, CaseIterable, Identifiable {
    case p360 = "360"
    case p480 = "480"
    case p720 = "720"
    case p1080 = "1080"
    case audio = "audio"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .p360: return "360p"
        case .p480: return "480p"
        case .p720: return "720p"
        case .p1080: return "1080p"
        case .audio: return "M4A Audio"
        }
    }

    var shortLabel: String {
        switch self {
        case .audio: return "M4A"
        default: return "\(rawValue)p"
        }
    }
}

struct ThemePalette {
    let name: String
    let label: String
    let isLight: Bool
    let background: Color
    let surface: Color
    let elevated: Color
    let border: Color
    let text: Color
    let muted: Color
    let accent: Color

    static let all: [ThemePalette] = [
        .obsidian,
        .midnight,
        .espresso,
        .light,
    ]

    static func named(_ name: String) -> ThemePalette {
        all.first { $0.name == name } ?? .obsidian
    }

    static let obsidian = ThemePalette(
        name: "obsidian",
        label: "Obsidian",
        isLight: false,
        background: Color(red: 0.055, green: 0.055, blue: 0.059),
        surface: Color(red: 0.094, green: 0.094, blue: 0.102),
        elevated: Color(red: 0.133, green: 0.133, blue: 0.145),
        border: Color.white.opacity(0.08),
        text: Color(red: 0.96, green: 0.96, blue: 0.97),
        muted: Color(red: 0.62, green: 0.62, blue: 0.65),
        accent: Color(red: 1.0, green: 0.0, blue: 0.2)
    )

    static let midnight = ThemePalette(
        name: "midnight",
        label: "Midnight",
        isLight: false,
        background: Color(red: 0.043, green: 0.059, blue: 0.090),
        surface: Color(red: 0.075, green: 0.098, blue: 0.145),
        elevated: Color(red: 0.114, green: 0.145, blue: 0.208),
        border: Color.white.opacity(0.09),
        text: Color(red: 0.95, green: 0.97, blue: 1.0),
        muted: Color(red: 0.59, green: 0.66, blue: 0.76),
        accent: Color(red: 1.0, green: 0.0, blue: 0.2)
    )

    static let espresso = ThemePalette(
        name: "espresso",
        label: "Espresso",
        isLight: false,
        background: Color(red: 0.071, green: 0.059, blue: 0.051),
        surface: Color(red: 0.114, green: 0.094, blue: 0.082),
        elevated: Color(red: 0.157, green: 0.129, blue: 0.114),
        border: Color(red: 1.0, green: 0.95, blue: 0.90).opacity(0.09),
        text: Color(red: 0.97, green: 0.94, blue: 0.91),
        muted: Color(red: 0.69, green: 0.63, blue: 0.58),
        accent: Color(red: 0.96, green: 0.19, blue: 0.24)
    )

    static let light = ThemePalette(
        name: "light",
        label: "Light",
        isLight: true,
        background: Color(red: 0.965, green: 0.965, blue: 0.973),
        surface: Color.white,
        elevated: Color(red: 0.933, green: 0.933, blue: 0.945),
        border: Color.black.opacity(0.08),
        text: Color(red: 0.08, green: 0.08, blue: 0.09),
        muted: Color(red: 0.41, green: 0.41, blue: 0.45),
        accent: Color(red: 0.95, green: 0.0, blue: 0.18)
    )
}

enum Formatters {
    static func duration(_ seconds: Int) -> String {
        guard seconds > 0 else { return "0:00" }
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        let s = seconds % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    static func bytes(_ count: Int64) -> String {
        guard count > 0 else { return "0 MB" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: count)
    }

    static func speed(_ bytesPerSec: Int64) -> String {
        guard bytesPerSec > 0 else { return "" }
        let mb = Double(bytesPerSec) / (1024 * 1024)
        if mb >= 1.0 {
            return String(format: "%.1f MB/s", mb)
        }
        let kb = Double(bytesPerSec) / 1024
        return String(format: "%.0f KB/s", kb)
    }

    static func eta(_ seconds: Int) -> String {
        guard seconds > 0 else { return "" }
        if seconds < 60 { return "\(seconds)s left" }
        let m = seconds / 60
        if m < 60 { return "\(m)m left" }
        return "\(m / 60)h \(m % 60)m left"
    }

    static func views(_ count: Int) -> String {
        guard count > 0 else { return "" }
        if count >= 1_000_000_000 {
            return String(format: "%.1fB views", Double(count) / 1_000_000_000)
        }
        if count >= 1_000_000 {
            return String(format: "%.1fM views", Double(count) / 1_000_000)
        }
        if count >= 1_000 {
            return String(format: "%.1fK views", Double(count) / 1_000)
        }
        return "\(count) views"
    }

    static func uploadDate(_ yyyymmdd: String) -> String {
        guard yyyymmdd.count == 8 else { return "" }
        let input = DateFormatter()
        input.locale = Locale(identifier: "en_US_POSIX")
        input.dateFormat = "yyyyMMdd"
        guard let date = input.date(from: yyyymmdd) else { return "" }
        let rel = RelativeDateTimeFormatter()
        rel.unitsStyle = .short
        return rel.localizedString(for: date, relativeTo: Date())
    }

    static func metaLine(views: Int, uploadDate: String) -> String {
        [Formatters.views(views), Formatters.uploadDate(uploadDate)]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}
