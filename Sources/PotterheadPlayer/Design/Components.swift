import AppKit
import PotterheadCore
import SwiftUI

struct BrandCrest: View {
    var size: CGFloat = 54
    var accent: Color = Color(hex: 0xD4A84B)

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(
                    RadialGradient(
                        colors: [accent.opacity(0.24), CinemaTheme.slate, CinemaTheme.obsidian],
                        center: .center,
                        startRadius: 2,
                        endRadius: size * 0.65
                    )
                )
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .strokeBorder(accent.opacity(0.75), lineWidth: max(1.2, size * 0.032))
            Image(systemName: "play.fill")
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(hex: 0xF7D88B), accent],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .offset(x: size * 0.03)
            Image(systemName: "sparkle")
                .font(.system(size: size * 0.18, weight: .semibold))
                .foregroundStyle(Color(hex: 0xFBEAB8))
                .offset(x: size * 0.24, y: -size * 0.24)
        }
        .frame(width: size, height: size)
        .shadow(color: accent.opacity(0.25), radius: 14, y: 4)
    }
}

struct RemoteArtworkView: View {
    let url: URL?
    var fallbackTitle: String = ""
    var contentMode: ContentMode = .fill
    var cornerRadius: CGFloat = 10

    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: contentMode)
                    case .failure:
                        placeholder
                    case .empty:
                        ZStack {
                            CinemaTheme.slate
                            ProgressView()
                                .controlSize(.small)
                                .tint(CinemaTheme.textSecondary.opacity(0.5))
                        }
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(
                colors: [CinemaTheme.surface, CinemaTheme.slate],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 8) {
                Image(systemName: "sparkles.tv")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(CinemaTheme.textMuted.opacity(0.7))
                if !fallbackTitle.isEmpty {
                    Text(fallbackTitle)
                        .font(CinemaTheme.vazir(12, weight: .medium))
                        .foregroundStyle(CinemaTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .padding(.horizontal, 10)
                }
            }
        }
    }
}

struct OfflineArtworkView: View {
    let data: Data?
    var fallbackTitle: String = ""
    var cornerRadius: CGFloat = 10

    var body: some View {
        Group {
            if let data, let nsImage = NSImage(data: data) {
                Image(nsImage: nsImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                RemoteArtworkView(url: nil, fallbackTitle: fallbackTitle, cornerRadius: cornerRadius)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct BadgePill: View {
    let text: String
    var foreground: Color = CinemaTheme.textPrimary
    var background: Color = CinemaTheme.surfaceElevated.opacity(0.88)
    var border: Color = CinemaTheme.border

    var body: some View {
        Text(text)
            .font(CinemaTheme.vazir(11, weight: .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(background))
            .overlay(Capsule().strokeBorder(border, lineWidth: 0.7))
    }
}

struct LoadingView: View {
    let message: String
    var accent: Color

    var body: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
                .tint(accent)
            Text(message)
                .font(CinemaTheme.vazir(14, weight: .medium))
                .foregroundStyle(CinemaTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CinemaTheme.obsidian)
    }
}

struct ErrorStateView: View {
    let message: String
    var retryAction: (() -> Void)?
    var secondaryLabel: String?
    var secondaryAction: (() -> Void)?
    var accent: Color

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 36))
                .foregroundStyle(CinemaTheme.statusWarn)
            Text(message)
                .font(CinemaTheme.vazir(14, weight: .medium))
                .foregroundStyle(CinemaTheme.textPrimary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            HStack(spacing: 12) {
                if let retryAction {
                    Button("تلاش مجدد", action: retryAction)
                        .buttonStyle(PrimaryGoldButtonStyle(accent: accent))
                }
                if let secondaryLabel, let secondaryAction {
                    Button(secondaryLabel, action: secondaryAction)
                        .buttonStyle(SecondaryGhostButtonStyle())
                }
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CinemaTheme.obsidian)
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String
    var actionLabel: String?
    var action: (() -> Void)?
    var accent: Color

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(accent.opacity(0.75))
            Text(title)
                .font(CinemaTheme.vazir(17, weight: .bold))
                .foregroundStyle(CinemaTheme.textPrimary)
            Text(subtitle)
                .font(CinemaTheme.vazir(13))
                .foregroundStyle(CinemaTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            if let actionLabel, let action {
                Button(actionLabel, action: action)
                    .buttonStyle(SecondaryGhostButtonStyle())
                    .padding(.top, 4)
            }
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct PosterCardView: View {
    let title: TitleItem
    let baseURL: URL
    let accent: Color
    let onSelect: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    RemoteArtworkView(
                        url: AppConfig.resolveMediaURL(title.posterLocal, baseURL: baseURL),
                        fallbackTitle: title.titleFa,
                        cornerRadius: 11
                    )
                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(isHovered ? accent.opacity(0.85) : CinemaTheme.border.opacity(0.7), lineWidth: isHovered ? 1.5 : 0.8)
                    )

                    if let avg = title.ratingSummary?.average, avg > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 9))
                            Text(Formatters.formatScore(avg))
                                .font(CinemaTheme.vazir(11, weight: .bold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(CinemaTheme.obsidian)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(accent))
                        .padding(8)
                    }
                }
                .shadow(color: Color.black.opacity(isHovered ? 0.5 : 0.25), radius: isHovered ? 14 : 6, y: isHovered ? 8 : 3)
                .scaleEffect(isHovered ? 1.025 : 1.0)
                .animation(.easeOut(duration: 0.16), value: isHovered)

                Text(title.titleFa)
                    .font(CinemaTheme.vazir(13, weight: .semibold))
                    .foregroundStyle(CinemaTheme.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(Formatters.titleTypeFa(title.type))
                    if let year = title.releaseYear {
                        Text("·")
                        Text(PhoneUtils.toPersianDigits("\(year)"))
                            .monospacedDigit()
                    }
                }
                .font(CinemaTheme.vazir(11))
                .foregroundStyle(CinemaTheme.textSecondary)
                .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
