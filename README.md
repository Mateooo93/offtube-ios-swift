# OffTube for iPhone (Native SwiftUI)

100% native **SwiftUI + AVKit + AVFoundation** iPhone app powered by an embedded **CPython 3.13 + `yt-dlp`** runtime (reusing the tested `vault.py` and `media.py` backend with zero WebKit/HTML UI).

## Build `OffTube.ipa` via GitHub Actions (No Mac or `Xcode.xip` Required)

1. Push this `ios-swift/` folder as the root of a GitHub repo.
2. In GitHub → **Actions** → **Build SwiftUI iOS IPA** → **Run workflow**.
3. Wait ~3–4 minutes for the `macos-latest` runner to:
   - Fetch BeeWare `Python-3.13-iOS-support.b20` (SHA-256 verified), latest `yt-dlp`, and `certifi`
   - Generate `OffTube.xcodeproj` with XcodeGen
   - Compile the native SwiftUI arm64 Release binary
   - Embed `Python.framework` + `lib-dynload` frameworks + `yt-dlp` + `certifi`
   - Ad-hoc sign bottom-up and package `Build/OffTube.ipa`
4. Download the **`OffTube-SwiftUI-IPA`** artifact, unzip `OffTube.ipa`, and install it on your iPhone with **[iLoader](https://iloader.app/)**.

> **Note:** If you push the workflow file from the CLI with `gh`, make sure your token has the `workflow` scope (`gh auth refresh -s workflow`).

## Features
- **Native SwiftUI & SF Symbols** — silky `LazyVGrid`/`List` scrolling, zero HTML/WebKit lag
- **Library** — filters (`All`, `Favorites`, `Watch Later`, `Audio`, `Unwatched`, playlists), sort (`Recent`, `Last Played`, `Title`, `Duration`, `Size`, `Oldest`), Grid/List toggle, Files importer (`MP4`, `MOV`, `M4A`, `MP3`, `.offtube`), notes/tags/bookmarks, M4A audio extraction, clip exporter
- **Playlists** — paste any YouTube playlist link right at the top (with one-tap clipboard Paste), interactive **Playlist Picker Sheet** (checkboxes, All/Unsaved/None, episode filter, quality chips, auto-create playlist, live duration total), rename/delete local playlists
- **Search** — keywords, `@handles`, channel URLs, video URLs, playlist URLs, direct HTTPS media links, recent search history chips, saved channels, in-app Safari preview
- **Downloads** — live speed/ETA, solid `#FF0033` progress bar, working **Pause / Resume / Stop & Remove** per item plus **Pause All / Resume All / Retry Errors / Clear Errors / Stop All**
- **Native Player** — `AVPlayerViewController` + Picture-in-Picture + background audio, custom solid `#FF0033` seekbar, `0.5×–2.0×` speed, Repeat, A–B Loop, Bookmarks, Chapters, Notes, Sleep Timer (`15/30/60m` + end of video), floating MiniPlayer bar
- **Settings** — storage breakdown bar, Clean Watched Non-Favorites, Offline Mode, Default Quality, Concurrent Downloads (`1–3`), 4 themes (`Obsidian`, `Midnight`, `Espresso`, `Light`)

## License and attribution

Original source is licensed under [GPL-3.0-only](LICENSE), with a reasonable author attribution term under GPLv3 section 7(b). See [ATTRIBUTION.md](ATTRIBUTION.md) for the term and licensing scope. Third-party components retain their own licenses.
