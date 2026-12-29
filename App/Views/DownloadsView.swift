// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject var store: VaultStore

    private var activeJobs: [DownloadJob] {
        store.jobs.filter { $0.isActive }
    }

    private var pausedJobs: [DownloadJob] {
        store.jobs.filter { $0.status == "paused" }
    }

    private var errorJobs: [DownloadJob] {
        store.jobs.filter { $0.status == "error" }
    }

    private var orderedJobs: [DownloadJob] {
        store.jobs.sorted { lhs, rhs in
            let rank: (String) -> Int = { status in
                switch status {
                case "saving", "joining": return 0
                case "queued": return 1
                case "paused": return 2
                case "error": return 3
                default: return 4
                }
            }
            return rank(lhs.status) < rank(rhs.status)
        }
    }

    var body: some View {
        let theme = store.theme

        NavigationStack {
            VStack(spacing: 0) {
                if !store.jobs.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            if !activeJobs.isEmpty {
                                Button {
                                    store.pauseAllJobs()
                                } label: {
                                    Label("Pause All", systemImage: "pause.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(theme.elevated)
                                        .foregroundColor(theme.text)
                                        .cornerRadius(16)
                                }
                            }
                            if !pausedJobs.isEmpty {
                                Button {
                                    store.resumeAllJobs()
                                } label: {
                                    Label("Resume All", systemImage: "play.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(theme.accent)
                                        .foregroundColor(.white)
                                        .cornerRadius(16)
                                }
                            }
                            if !errorJobs.isEmpty {
                                Button {
                                    store.retryAllJobs()
                                } label: {
                                    Label("Retry Errors", systemImage: "arrow.clockwise")
                                        .font(.system(size: 12, weight: .semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(theme.elevated)
                                        .foregroundColor(theme.text)
                                        .cornerRadius(16)
                                }
                                Button {
                                    store.clearErrorJobs()
                                } label: {
                                    Text("Clear Errors")
                                        .font(.system(size: 12, weight: .semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(theme.elevated)
                                        .foregroundColor(theme.muted)
                                        .cornerRadius(16)
                                }
                            }
                            Button(role: .destructive) {
                                store.cancelAllJobs()
                            } label: {
                                Label("Stop All", systemImage: "xmark.circle.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Color.red.opacity(0.18))
                                    .foregroundColor(.red)
                                    .cornerRadius(16)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                }

                ScrollView {
                    if store.jobs.isEmpty {
                        EmptyStateCard(
                            icon: "arrow.down.circle",
                            title: "No Active Downloads",
                            message: "Search YouTube or paste a playlist link to queue offline downloads.",
                            buttonTitle: "Search Videos"
                        ) {
                            store.selectedTab = .search
                        }
                        .padding(.top, 24)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(orderedJobs) { job in
                                DownloadJobRow(job: job)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 90)
                    }
                }
            }
            .background(theme.background.ignoresSafeArea())
            .navigationTitle("Downloads")
        }
    }
}

private struct DownloadJobRow: View {
    @EnvironmentObject var store: VaultStore
    let job: DownloadJob

    var body: some View {
        let theme = store.theme

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(job.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(theme.text)
                        .lineLimit(2)

                    HStack(spacing: 6) {
                        Text(job.quality == "audio" ? "M4A" : "\(job.quality)p")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(theme.elevated)
                            .foregroundColor(theme.text)
                            .cornerRadius(4)

                        if !job.playlist.isEmpty {
                            Text(job.playlist)
                                .font(.system(size: 11))
                                .foregroundColor(theme.muted)
                                .lineLimit(1)
                        }

                        statusText
                    }
                }

                Spacer(minLength: 4)

                HStack(spacing: 6) {
                    if job.status == "saving" || job.status == "queued" || job.status == "joining" {
                        Button {
                            store.pauseJob(job.id)
                        } label: {
                            Image(systemName: "pause.fill")
                                .font(.system(size: 13))
                                .foregroundColor(theme.text)
                                .frame(width: 34, height: 34)
                                .background(theme.elevated)
                                .cornerRadius(17)
                        }
                    } else {
                        Button {
                            store.retryJob(job.id)
                        } label: {
                            Image(systemName: job.status == "error" ? "arrow.clockwise" : "play.fill")
                                .font(.system(size: 13))
                                .foregroundColor(.white)
                                .frame(width: 34, height: 34)
                                .background(theme.accent)
                                .cornerRadius(17)
                        }
                    }

                    Button {
                        store.cancelJob(job.id)
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.red)
                            .frame(width: 34, height: 34)
                            .background(Color.red.opacity(0.16))
                            .cornerRadius(17)
                    }
                }
            }

            SolidRedProgressBar(
                fraction: Double(max(0, min(100, job.percent))) / 100.0,
                height: 4,
                trackColor: theme.elevated,
                fillColor: job.status == "error" ? .orange : (job.status == "paused" ? theme.muted : theme.accent)
            )
            .cornerRadius(2)

            if !job.error.isEmpty {
                Text(job.error)
                    .font(.system(size: 11))
                    .foregroundColor(.orange)
                    .lineLimit(2)
            }
        }
        .padding(12)
        .background(theme.surface)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(theme.border, lineWidth: 1)
        )
    }

    private var statusText: some View {
        let theme = store.theme
        let text: String
        switch job.status {
        case "saving":
            let parts = [
                "\(job.percent)%",
                Formatters.speed(job.speed),
                Formatters.eta(job.eta),
            ].filter { !$0.isEmpty }
            text = parts.joined(separator: " · ")
        case "joining":
            text = "Combining tracks…"
        case "queued":
            text = "Queued"
        case "paused":
            text = "Paused · \(job.percent)%"
        case "error":
            text = "Failed"
        default:
            text = job.status.capitalized
        }
        return Text(text)
            .font(.system(size: 11, design: .monospaced))
            .foregroundColor(job.status == "error" ? .orange : theme.muted)
    }
}
