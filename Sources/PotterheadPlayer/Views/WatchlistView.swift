import PotterheadCore
import SwiftUI

struct WatchlistView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var isRefreshing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HStack {
                    Text("لیست من و ادامه تماشا")
                        .font(CinemaTheme.vazir(24, weight: .heavy))
                        .foregroundStyle(CinemaTheme.textPrimary)
                    Spacer()
                    Button {
                        Task {
                            isRefreshing = true
                            await env.syncQueue.flush()
                            await env.catalog.refreshUserSync()
                            isRefreshing = false
                        }
                    } label: {
                        Label(isRefreshing ? "در حال همگام‌سازی..." : "همگام‌سازی با سایت", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(SecondaryGhostButtonStyle())
                    .disabled(isRefreshing)
                }

                // Watchlist
                VStack(alignment: .leading, spacing: 14) {
                    Text("نشان‌شده‌ها")
                        .font(CinemaTheme.vazir(18, weight: .bold))
                        .foregroundStyle(env.accentColor)

                    if env.catalog.watchlistItems.isEmpty {
                        Text("هنوز اثری را به لیست تماشای خود اضافه نکرده‌اید.")
                            .font(CinemaTheme.vazir(13))
                            .foregroundStyle(CinemaTheme.textSecondary)
                            .padding(.vertical, 12)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 165, maximum: 200), spacing: 18)], spacing: 22) {
                            ForEach(env.catalog.watchlistItems) { rec in
                                if let title = rec.titleId {
                                    PosterCardView(title: title, baseURL: env.api.baseURL, accent: env.accentColor) {
                                        env.openTitle(slug: title.slug)
                                    }
                                }
                            }
                        }
                    }
                }

                // History / Progress
                VStack(alignment: .leading, spacing: 14) {
                    Text("تاریخچه و پیشرفت تماشا")
                        .font(CinemaTheme.vazir(18, weight: .bold))
                        .foregroundStyle(env.accentColor)

                    if env.catalog.progressItems.isEmpty {
                        Text("هنوز قسمتی را تماشا نکرده‌اید.")
                            .font(CinemaTheme.vazir(13))
                            .foregroundStyle(CinemaTheme.textSecondary)
                            .padding(.vertical, 12)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(env.catalog.progressItems) { rec in
                                if let ep = rec.episodeId {
                                    Button {
                                        env.playOnline(slug: ep.slug, titleFa: ep.titleFa)
                                    } label: {
                                        HStack(spacing: 14) {
                                            RemoteArtworkView(
                                                url: AppConfig.resolveMediaURL(ep.stillLocal ?? rec.titleId?.backdropLocal, baseURL: env.api.baseURL),
                                                fallbackTitle: ep.titleFa,
                                                cornerRadius: 8
                                            )
                                            .frame(width: 120, height: 68)

                                            VStack(alignment: .leading, spacing: 5) {
                                                Text(rec.titleId?.titleFa ?? ep.titleFa)
                                                    .font(CinemaTheme.vazir(14, weight: .bold))
                                                    .foregroundStyle(CinemaTheme.textPrimary)
                                                Text("\(ep.codeLabel) · \(ep.titleFa)")
                                                    .font(CinemaTheme.vazir(12))
                                                    .foregroundStyle(CinemaTheme.textSecondary)
                                                ProgressView(value: rec.fraction)
                                                    .tint(rec.completed ? CinemaTheme.statusReady : env.accentColor)
                                            }

                                            Spacer()

                                            Text(rec.completed ? "تکمیل‌شده" : Formatters.formatTimePersian(rec.positionSec))
                                                .font(CinemaTheme.vazir(12, weight: .semibold))
                                                .foregroundStyle(rec.completed ? CinemaTheme.statusReady : CinemaTheme.textSecondary)
                                                .monospacedDigit()
                                        }
                                        .padding(12)
                                        .background(RoundedRectangle(cornerRadius: 11).fill(CinemaTheme.slate))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .padding(36)
        }
        .background(CinemaTheme.obsidian)
        .task {
            await env.syncQueue.flush()
            await env.catalog.refreshUserSync()
        }
    }
}
