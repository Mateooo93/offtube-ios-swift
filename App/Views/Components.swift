// Original work by Mateooo93 and contributors. See ATTRIBUTION.md for GPLv3 section 7(b) attribution terms.
import SafariServices
import SwiftUI

struct LocalThumbnailView: View {
    @EnvironmentObject var store: VaultStore
    let item: VaultItem
    let height: CGFloat?

    var body: some View {
        let theme = store.theme
        ZStack(alignment: .bottomTrailing) {
            if let img = store.thumbnail(for: item.id) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(theme.elevated)
                    .overlay(
                        Image(systemName: item.audio ? "waveform" : "play.rectangle.fill")
                            .font(.system(size: 26, weight: .regular))
                            .foregroundColor(theme.muted.opacity(0.6))
                    )
            }

            if item.duration > 0 {
                Text(Formatters.duration(item.duration))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.82))
                    .cornerRadius(4)
                    .padding(6)
            }

            if item.progressFraction > 0.01 {
                VStack {
                    Spacer()
                    SolidRedProgressBar(fraction: item.progressFraction, height: 3)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
        .cornerRadius(10)
    }
}

struct RemoteThumbnailView: View {
    @EnvironmentObject var store: VaultStore
    let url: URL?
    let duration: Int
    var width: CGFloat? = nil
    var height: CGFloat = 86

    var body: some View {
        let theme = store.theme
        ZStack(alignment: .bottomTrailing) {
            if let url = url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        Rectangle()
                            .fill(theme.elevated)
                            .overlay(
                                Image(systemName: "play.fill")
                                    .foregroundColor(theme.muted.opacity(0.5))
                            )
                    }
                }
            } else {
                Rectangle()
                    .fill(theme.elevated)
                    .overlay(
                        Image(systemName: "link")
                            .foregroundColor(theme.muted)
                    )
            }

            if duration > 0 {
                Text(Formatters.duration(duration))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.84))
                    .cornerRadius(4)
                    .padding(5)
            }
        }
        .frame(width: width, height: height)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .clipped()
        .cornerRadius(8)
    }
}

struct SolidRedProgressBar: View {
    let fraction: Double
    var height: CGFloat = 3
    var trackColor: Color = Color.white.opacity(0.22)
    var fillColor: Color = Color(red: 1.0, green: 0.0, blue: 0.2)

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(trackColor)
                Rectangle()
                    .fill(fillColor)
                    .frame(width: max(0, min(geo.size.width, geo.size.width * fraction)))
            }
        }
        .frame(height: height)
        .clipped()
    }
}

struct FilterChip: View {
    @EnvironmentObject var store: VaultStore
    let title: String
    var icon: String? = nil
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let theme = store.theme
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(selected ? theme.text : theme.elevated)
            .foregroundColor(selected ? theme.background : theme.text)
            .cornerRadius(18)
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(theme.border, lineWidth: selected ? 0 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct EmptyStateCard: View {
    @EnvironmentObject var store: VaultStore
    let icon: String
    let title: String
    let message: String
    var buttonTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        let theme = store.theme
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 40, weight: .light))
                .foregroundColor(theme.muted)
            Text(title)
                .font(.headline)
                .foregroundColor(theme.text)
            Text(message)
                .font(.subheadline)
                .foregroundColor(theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            if let buttonTitle = buttonTitle, let action = action {
                Button(action: action) {
                    Text(buttonTitle)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(theme.accent)
                        .foregroundColor(.white)
                        .cornerRadius(20)
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}

struct QualityDownloadButton: View {
    @EnvironmentObject var store: VaultStore
    let title: String
    let onSelect: (String) -> Void

    var body: some View {
        Menu {
            ForEach(VideoQuality.allCases) { q in
                Button {
                    onSelect(q.rawValue)
                } label: {
                    Label(q.label, systemImage: q == .audio ? "waveform" : "arrow.down.circle")
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.down.to.line")
                    .font(.system(size: 12, weight: .bold))
                if !title.isEmpty {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                }
            }
            .padding(.horizontal, title.isEmpty ? 9 : 11)
            .padding(.vertical, 7)
            .background(store.theme.elevated)
            .foregroundColor(store.theme.text)
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(store.theme.border, lineWidth: 1)
            )
        }
    }
}

struct ToastBanner: View {
    @EnvironmentObject var store: VaultStore
    let text: String

    var body: some View {
        let theme = store.theme
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundColor(theme.background)
            .lineLimit(2)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.text.opacity(0.96))
            .cornerRadius(22)
            .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
            .padding(.horizontal, 20)
    }
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}
