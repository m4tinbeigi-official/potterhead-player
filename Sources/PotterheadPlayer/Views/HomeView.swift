import PotterheadCore
import SwiftUI

struct HomeView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        Group {
            if env.catalog.isLoadingHome && env.catalog.home == nil {
                LoadingView(message: "در حال دریافت کاتالوگ هری پاتر...", accent: env.accentColor)
            } else if let error = env.catalog.homeError, env.catalog.home == nil {
                ErrorStateView(
                    message: error,
                    retryAction: { Task { await env.catalog.loadHome() } },
                    secondaryLabel: env.vault.items.isEmpty ? nil : "رفتن به دانلودهای آفلاین",
                    secondaryAction: env.vault.items.isEmpty ? nil : { env.selectedSection = .downloads },
                    accent: env.accentColor
                )
            } else if let home = env.catalog.home {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: 34) {
                        if let hero = home.hero {
                            heroSection(hero)
                        }

                        if !env.catalog.progressItems.isEmpty {
                            continueWatchingRow
                        }

                        if !home.latestEpisodes.isEmpty {
                            latestEpisodesRow(home.latestEpisodes)
                        }

                        if !home.series.isEmpty {
                            posterRow(title: "سریال‌ها", items: home.series, seeAll: .series)
                        }

                        if !home.movies.isEmpty {
                            posterRow(title: "فیلم‌های سینمایی", items: home.movies, seeAll: .movies)
                        }

                        if !home.extras.isEmpty {
                            posterRow(title: "مستندها، پشت‌صحنه و ویژه‌برنامه‌ها", items: home.extras, seeAll: .extras)
                        }

                        Spacer(minLength: 32)
                    }
                }
                .background(CinemaTheme.obsidian)
                .refreshable {
                    await env.syncQueue.flush()
                    await env.catalog.loadHome()
                }
            } else {
                EmptyStateView(
                    icon: "sparkles.tv",
                    title: "کاتالوگ هنوز بارگذاری نشده است",
                    subtitle: "برای دریافت فیلم‌ها و سریال‌های هری پاتر روی دکمه زیر کلیک کنید.",
                    actionLabel: "بارگذاری کاتالوگ",
                    action: { Task { await env.catalog.loadHome() } },
                    accent: env.accentColor
                )
            }
        }
        .background(CinemaTheme.obsidian)
        .task {
            if env.catalog.home == nil {
                await env.catalog.loadHome()
            }
        }
    }

    private func heroSection(_ hero: TitleItem) -> some View {
        ZStack(alignment: .bottomLeading) {
            RemoteArtworkView(
                url: AppConfig.resolveMediaURL(hero.backdropLocal ?? hero.posterLocal, baseURL: env.api.baseURL),
                fallbackTitle: hero.titleFa,
                cornerRadius: 0
            )
            .frame(height: 430)
            .frame(maxWidth: .infinity)
            .clipped()
            .overlay(
                LinearGradient(
                    colors: [
                        CinemaTheme.obsidian.opacity(0.95),
                        CinemaTheme.obsidian.opacity(0.68),
                        CinemaTheme.obsidian.opacity(0.18),
                    ],
                    startPoint: .trailing,
                    endPoint: .leading
                )
            )
            .overlay(
                LinearGradient(
                    colors: [CinemaTheme.obsidian, CinemaTheme.obsidian.opacity(0.15), .clear],
                    startPoint: .bottom,
                    endPoint: .top
                )
            )

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    BadgePill(
                        text: Formatters.titleTypeFa(hero.type),
                        foreground: CinemaTheme.obsidian,
                        background: env.accentColor,
                        border: .clear
                    )
                    if let year = hero.releaseYear {
                        BadgePill(text: PhoneUtils.toPersianDigits("\(year)"))
                    }
                    if let status = hero.status, !Formatters.titleStatusFa(status).isEmpty {
                        BadgePill(text: Formatters.titleStatusFa(status))
                    }
                    if let avg = hero.ratingSummary?.average, avg > 0 {
                        BadgePill(text: "★ \(Formatters.formatScore(avg))")
                    }
                }

                Text(hero.titleFa)
                    .font(CinemaTheme.vazir(38, weight: .heavy))
                    .foregroundStyle(CinemaTheme.textPrimary)
                    .shadow(color: .black.opacity(0.6), radius: 12, y: 4)

                if let en = hero.titleEn, !en.isEmpty {
                    Text(en)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(env.accentColor)
                        .environment(\.layoutDirection, .leftToRight)
                }

                if let synopsis = hero.synopsisFa, !synopsis.isEmpty {
                    Text(synopsis)
                        .font(CinemaTheme.vazir(14))
                        .foregroundStyle(CinemaTheme.textPrimary.opacity(0.86))
                        .lineSpacing(5)
                        .lineLimit(3)
                        .frame(maxWidth: 560, alignment: .leading)
                }

                HStack(spacing: 12) {
                    Button {
                        env.openTitle(slug: hero.slug)
                    } label: {
                        Label("مشاهده و پخش", systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryGoldButtonStyle(accent: env.accentColor))

                    let isSaved = env.catalog.isSavedInWatchlist(titleId: hero.id)
                    Button {
                        Task { _ = await env.catalog.toggleWatchlist(title: hero) }
                    } label: {
                        Label(
                            isSaved ? "در لیست من" : "افزودن به لیست من",
                            systemImage: isSaved ? "bookmark.fill" : "bookmark"
                        )
                    }
                    .buttonStyle(SecondaryGhostButtonStyle(borderColor: isSaved ? env.accentColor : CinemaTheme.border))
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, 36)
            .padding(.bottom, 34)
        }
        .frame(height: 430)
    }

    private var continueWatchingRow: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("ادامه تماشا", icon: "play.circle.fill")

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(env.catalog.progressItems.filter { !$0.completed }.prefix(12)) { rec in
                        if let ep = rec.episodeId {
                            Button {
                                env.playOnline(slug: ep.slug, titleFa: ep.titleFa)
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    ZStack(alignment: .bottom) {
                                        RemoteArtworkView(
                                            url: AppConfig.resolveMediaURL(ep.stillLocal ?? rec.titleId?.backdropLocal, baseURL: env.api.baseURL),
                                            fallbackTitle: ep.titleFa,
                                            cornerRadius: 10
                                        )
                                        .frame(width: 260, height: 146)

                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                Rectangle().fill(Color.black.opacity(0.65))
                                                Rectangle()
                                                    .fill(env.accentColor)
                                                    .frame(width: geo.size.width * rec.fraction)
                                            }
                                        }
                                        .frame(height: 4)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(CinemaTheme.border.opacity(0.8), lineWidth: 0.8)
                                    )

                                    Text(rec.titleId?.titleFa ?? ep.titleFa)
                                        .font(CinemaTheme.vazir(13, weight: .bold))
                                        .foregroundStyle(CinemaTheme.textPrimary)
                                        .lineLimit(1)
                                    Text("\(ep.codeLabel) · \(ep.titleFa)")
                                        .font(CinemaTheme.vazir(11.5))
                                        .foregroundStyle(CinemaTheme.textSecondary)
                                        .lineLimit(1)
                                }
                                .frame(width: 260)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 36)
            }
        }
    }

    private func latestEpisodesRow(_ episodes: [EpisodeItem]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("جدیدترین قسمت‌ها", icon: "clock.fill")

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(episodes) { ep in
                        Button {
                            if ep.isPlayable {
                                env.playOnline(slug: ep.slug, titleFa: ep.titleFa)
                            } else if let tSlug = ep.titleRef?.slug {
                                env.openTitle(slug: tSlug)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ZStack(alignment: .topLeading) {
                                    RemoteArtworkView(
                                        url: AppConfig.resolveMediaURL(ep.stillLocal ?? ep.titleRef?.backdropLocal, baseURL: env.api.baseURL),
                                        fallbackTitle: ep.titleFa,
                                        cornerRadius: 10
                                    )
                                    .frame(width: 264, height: 148)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(CinemaTheme.border.opacity(0.8), lineWidth: 0.8)
                                    )

                                    HStack(spacing: 5) {
                                        if ep.isHdrAvailable {
                                            BadgePill(text: "HDR", foreground: CinemaTheme.obsidian, background: env.accentColor, border: .clear)
                                        }
                                        if ep.hasDualAudio == true {
                                            BadgePill(text: "دوزبانه")
                                        }
                                        if env.vault.isDownloaded(episodeId: ep.id) {
                                            BadgePill(text: "آفلاین", foreground: CinemaTheme.obsidian, background: CinemaTheme.statusReady, border: .clear)
                                        }
                                    }
                                    .padding(8)
                                }

                                Text(ep.titleFa)
                                    .font(CinemaTheme.vazir(13, weight: .bold))
                                    .foregroundStyle(CinemaTheme.textPrimary)
                                    .lineLimit(1)

                                HStack(spacing: 6) {
                                    if let titleName = ep.titleRef?.titleFa {
                                        Text(titleName)
                                        Text("·")
                                    }
                                    Text(ep.codeLabel).monospacedDigit()
                                    if let dur = ep.runtimeSec, dur > 0 {
                                        Text("·")
                                        Text(Formatters.formatDurationLabelFa(dur))
                                    }
                                }
                                .font(CinemaTheme.vazir(11))
                                .foregroundStyle(CinemaTheme.textSecondary)
                                .lineLimit(1)
                            }
                            .frame(width: 264)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 36)
            }
        }
    }

    private func posterRow(title: String, items: [TitleItem], seeAll: SidebarSection) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                sectionHeader(title, icon: seeAll.systemImage)
                Spacer()
                Button("مشاهده همه") {
                    env.selectedSection = seeAll
                    env.navPath.removeAll()
                }
                .buttonStyle(.plain)
                .font(CinemaTheme.vazir(12, weight: .semibold))
                .foregroundStyle(env.accentColor)
                .padding(.horizontal, 36)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 18) {
                    ForEach(items) { item in
                        PosterCardView(
                            title: item,
                            baseURL: env.api.baseURL,
                            accent: env.accentColor
                        ) {
                            env.openTitle(slug: item.slug)
                        }
                        .frame(width: 170)
                    }
                }
                .padding(.horizontal, 36)
            }
        }
    }

    private func sectionHeader(_ text: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(env.accentColor)
            Text(text)
                .font(CinemaTheme.vazir(18, weight: .heavy))
                .foregroundStyle(CinemaTheme.textPrimary)
        }
        .padding(.horizontal, 36)
    }
}
