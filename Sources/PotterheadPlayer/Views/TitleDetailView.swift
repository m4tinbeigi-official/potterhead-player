import PotterheadCore
import SwiftUI

struct TitleDetailView: View {
    @Environment(AppEnvironment.self) private var env
    let slug: String

    @State private var detail: TitleDetailResponse?
    @State private var isLoading = true
    @State private var error: String?
    @State private var selectedSeason: Int?
    @State private var savedInWatchlist = false
    @State private var downloadPickerEpisode: EpisodeItem?
    @State private var downloadOptions: [DownloadOption] = []
    @State private var downloadSubtitles: [SubtitleItem] = []
    @State private var isFetchingDownloads = false
    @State private var downloadMessage: String?

    var body: some View {
        Group {
            if isLoading {
                LoadingView(message: "در حال بارگذاری اطلاعات اثر...", accent: env.accentColor)
            } else if let error, detail == nil {
                ErrorStateView(message: error, retryAction: { Task { await load() } }, accent: env.accentColor)
            } else if let detail {
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        headerHero(detail.title)

                        if let msg = downloadMessage {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.down.circle.fill")
                                Text(msg).font(CinemaTheme.vazir(13, weight: .medium))
                                Spacer()
                                Button("مشاهده دانلودها") {
                                    env.selectedSection = .downloads
                                    env.navPath.removeAll()
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(env.accentColor)
                            }
                            .foregroundStyle(CinemaTheme.statusReady)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 10).fill(CinemaTheme.statusReady.opacity(0.12)))
                            .padding(.horizontal, 36)
                        }

                        episodesSection(detail)

                        if !detail.cast.isEmpty {
                            creditsSection(title: "بازیگران", credits: detail.cast)
                        }

                        if !detail.crew.isEmpty {
                            creditsSection(title: "عوامل تولید", credits: detail.crew)
                        }

                        Spacer(minLength: 40)
                    }
                }
                .background(CinemaTheme.obsidian)
            }
        }
        .background(CinemaTheme.obsidian)
        .task(id: slug) {
            await load()
        }
        .sheet(item: $downloadPickerEpisode) { ep in
            downloadPickerSheet(ep)
                .environment(env)
                .environment(\.layoutDirection, .rightToLeft)
                .preferredColorScheme(.dark)
        }
    }

    private func headerHero(_ title: TitleItem) -> some View {
        ZStack(alignment: .bottomLeading) {
            RemoteArtworkView(
                url: AppConfig.resolveMediaURL(title.backdropLocal, baseURL: env.api.baseURL),
                fallbackTitle: title.titleFa,
                cornerRadius: 0
            )
            .frame(height: 360)
            .frame(maxWidth: .infinity)
            .clipped()
            .overlay(
                LinearGradient(
                    colors: [CinemaTheme.obsidian.opacity(0.95), CinemaTheme.obsidian.opacity(0.75), CinemaTheme.obsidian.opacity(0.35)],
                    startPoint: .trailing,
                    endPoint: .leading
                )
            )
            .overlay(
                LinearGradient(colors: [CinemaTheme.obsidian, .clear], startPoint: .bottom, endPoint: .top)
            )

            HStack(alignment: .bottom, spacing: 26) {
                RemoteArtworkView(
                    url: AppConfig.resolveMediaURL(title.posterLocal, baseURL: env.api.baseURL),
                    fallbackTitle: title.titleFa,
                    cornerRadius: 12
                )
                .frame(width: 170, height: 255)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(CinemaTheme.border, lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.6), radius: 18, y: 8)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        BadgePill(text: Formatters.titleTypeFa(title.type), foreground: CinemaTheme.obsidian, background: env.accentColor, border: .clear)
                        if let year = title.releaseYear {
                            BadgePill(text: PhoneUtils.toPersianDigits("\(year)"))
                        }
                        if let status = title.status, !Formatters.titleStatusFa(status).isEmpty {
                            BadgePill(text: Formatters.titleStatusFa(status))
                        }
                        if let avg = title.ratingSummary?.average, avg > 0 {
                            BadgePill(text: "★ \(Formatters.formatScore(avg))")
                        }
                    }

                    Text(title.titleFa)
                        .font(CinemaTheme.vazir(32, weight: .heavy))
                        .foregroundStyle(CinemaTheme.textPrimary)

                    if let en = title.titleEn, !en.isEmpty {
                        Text(en)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(env.accentColor)
                            .environment(\.layoutDirection, .leftToRight)
                    }

                    if let synopsis = title.synopsisFa, !synopsis.isEmpty {
                        Text(synopsis)
                            .font(CinemaTheme.vazir(13.5))
                            .foregroundStyle(CinemaTheme.textSecondary)
                            .lineSpacing(5)
                            .lineLimit(4)
                            .frame(maxWidth: 620, alignment: .leading)
                    }

                    HStack(spacing: 12) {
                        if let firstPlayable = detail?.episodes.first(where: { $0.isPlayable }) ?? detail?.episodes.first {
                            Button {
                                if let offline = env.vault.item(forEpisodeId: firstPlayable.id) {
                                    env.playOffline(offline)
                                } else {
                                    env.playOnline(slug: firstPlayable.slug, titleFa: firstPlayable.titleFa)
                                }
                            } label: {
                                Label(
                                    title.type == "movie" ? "پخش فیلم" : "پخش قسمت اول",
                                    systemImage: "play.fill"
                                )
                            }
                            .buttonStyle(PrimaryGoldButtonStyle(accent: env.accentColor))
                        }

                        Button {
                            Task {
                                if let saved = await env.catalog.toggleWatchlist(title: title) {
                                    savedInWatchlist = saved
                                }
                            }
                        } label: {
                            Label(
                                savedInWatchlist ? "ذخیره‌شده در لیست من" : "افزودن به لیست من",
                                systemImage: savedInWatchlist ? "bookmark.fill" : "bookmark"
                            )
                        }
                        .buttonStyle(SecondaryGhostButtonStyle(borderColor: savedInWatchlist ? env.accentColor : CinemaTheme.border))
                    }
                    .padding(.top, 4)
                }
                Spacer()
            }
            .padding(.horizontal, 36)
            .padding(.bottom, 26)
        }
    }

    private func episodesSection(_ detail: TitleDetailResponse) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Text(detail.title.type == "movie" ? "نسخه قابل پخش و دانلود" : "قسمت‌ها")
                    .font(CinemaTheme.vazir(20, weight: .heavy))
                    .foregroundStyle(CinemaTheme.textPrimary)

                Spacer()

                if detail.seasons.count > 1 {
                    HStack(spacing: 6) {
                        ForEach(detail.seasons) { season in
                            let active = selectedSeason == season.seasonNumber
                            Button {
                                selectedSeason = season.seasonNumber
                            } label: {
                                Text(season.nameFa.isEmpty ? "فصل \(PhoneUtils.toPersianDigits("\(season.seasonNumber)"))" : season.nameFa)
                                    .font(CinemaTheme.vazir(12, weight: .semibold))
                                    .foregroundStyle(active ? CinemaTheme.obsidian : CinemaTheme.textSecondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(active ? env.accentColor : CinemaTheme.surface))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            let visible = selectedSeason == nil
                ? detail.episodes
                : detail.episodes.filter { $0.seasonNumber == selectedSeason }

            if visible.isEmpty {
                EmptyStateView(
                    icon: "film.stack",
                    title: "هنوز قسمتی منتشر نشده است",
                    subtitle: "به‌محض افزودن ویدیو در tv.potterhead.ir، اینجا نمایش داده می‌شود.",
                    accent: env.accentColor
                )
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(visible) { ep in
                        episodeRow(ep, title: detail.title)
                    }
                }
            }
        }
        .padding(.horizontal, 36)
    }

    private func episodeRow(_ ep: EpisodeItem, title: TitleItem) -> some View {
        let offline = env.vault.item(forEpisodeId: ep.id)
        let activeDl = env.downloads.activeTask(forEpisodeId: ep.id)

        return HStack(spacing: 16) {
            ZStack(alignment: .center) {
                RemoteArtworkView(
                    url: AppConfig.resolveMediaURL(ep.stillLocal ?? title.backdropLocal, baseURL: env.api.baseURL),
                    fallbackTitle: ep.titleFa,
                    cornerRadius: 9
                )
                .frame(width: 172, height: 97)
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(.white.opacity(0.92))
                    .shadow(color: .black.opacity(0.6), radius: 8)
            }
            .onTapGesture {
                if let offline {
                    env.playOffline(offline)
                } else {
                    env.playOnline(slug: ep.slug, titleFa: ep.titleFa)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(ep.codeLabel)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(env.accentColor)
                    Text(ep.titleFa)
                        .font(CinemaTheme.vazir(15, weight: .bold))
                        .foregroundStyle(CinemaTheme.textPrimary)
                        .lineLimit(1)
                }

                if let syn = ep.synopsisFa, !syn.isEmpty {
                    Text(syn)
                        .font(CinemaTheme.vazir(12.5))
                        .foregroundStyle(CinemaTheme.textSecondary)
                        .lineLimit(2)
                }

                HStack(spacing: 6) {
                    if let dur = ep.runtimeSec, dur > 0 {
                        BadgePill(text: Formatters.formatDurationLabelFa(dur))
                    }
                    if ep.isHdrAvailable {
                        BadgePill(text: "HDR", foreground: CinemaTheme.obsidian, background: env.accentColor, border: .clear)
                    }
                    if ep.media?.hasDualAudio == true || ep.hasDualAudio == true {
                        BadgePill(text: "دوزبانه")
                    }
                    if let avg = ep.ratingSummary?.average, avg > 0 {
                        BadgePill(text: "★ \(Formatters.formatScore(avg))")
                    }
                    if offline != nil {
                        BadgePill(text: "دانلودشده", foreground: CinemaTheme.obsidian, background: CinemaTheme.statusReady, border: .clear)
                    }
                }
            }

            Spacer()

            HStack(spacing: 8) {
                if let offline {
                    Button {
                        env.playOffline(offline)
                    } label: {
                        Label("پخش آفلاین", systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryGoldButtonStyle(accent: CinemaTheme.statusReady))
                } else {
                    Button {
                        env.playOnline(slug: ep.slug, titleFa: ep.titleFa)
                    } label: {
                        Label("پخش آنلاین", systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryGoldButtonStyle(accent: env.accentColor))

                    if let dl = activeDl {
                        Button {
                            env.selectedSection = .downloads
                            env.navPath.removeAll()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: dl.state == .downloading ? "arrow.down.circle.fill" : "pause.circle.fill")
                                Text("\(PhoneUtils.toPersianDigits("\(Int(dl.progressFraction * 100))"))٪")
                                    .monospacedDigit()
                            }
                        }
                        .buttonStyle(SecondaryGhostButtonStyle(borderColor: env.accentColor.opacity(0.6)))
                    } else {
                        Button {
                            Task { await prepareDownloads(for: ep) }
                        } label: {
                            Image(systemName: "arrow.down.to.line")
                                .font(.system(size: 14, weight: .bold))
                                .frame(width: 20)
                        }
                        .buttonStyle(SecondaryGhostButtonStyle())
                        .help("دانلود برای تماشای آفلاین درون پلیر")
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CinemaTheme.slate))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(CinemaTheme.border.opacity(0.65), lineWidth: 0.8))
    }

    private func creditsSection(title: String, credits: [CreditItem]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(CinemaTheme.vazir(18, weight: .heavy))
                .foregroundStyle(CinemaTheme.textPrimary)
                .padding(.horizontal, 36)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(credits) { c in
                        if let person = c.personId {
                            Button {
                                env.openPerson(slug: person.slug)
                            } label: {
                                VStack(spacing: 8) {
                                    RemoteArtworkView(
                                        url: AppConfig.resolveMediaURL(person.profileLocal, baseURL: env.api.baseURL),
                                        fallbackTitle: person.nameFa,
                                        cornerRadius: 36
                                    )
                                    .frame(width: 72, height: 72)
                                    .overlay(Circle().strokeBorder(CinemaTheme.border, lineWidth: 0.8))

                                    Text(person.nameFa)
                                        .font(CinemaTheme.vazir(12, weight: .bold))
                                        .foregroundStyle(CinemaTheme.textPrimary)
                                        .lineLimit(1)
                                    Text(c.characterId?.nameFa ?? c.roleFa ?? c.jobFa ?? "")
                                        .font(CinemaTheme.vazir(11))
                                        .foregroundStyle(CinemaTheme.textSecondary)
                                        .lineLimit(1)
                                }
                                .frame(width: 112)
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 12).fill(CinemaTheme.slate))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 36)
            }
        }
    }

    private func downloadPickerSheet(_ ep: EpisodeItem) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("انتخاب کیفیت دانلود")
                    .font(CinemaTheme.vazir(18, weight: .bold))
                    .foregroundStyle(CinemaTheme.textPrimary)
                Spacer()
                Button {
                    downloadPickerEpisode = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(CinemaTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            Text("\(ep.codeLabel) · \(ep.titleFa)")
                .font(CinemaTheme.vazir(13))
                .foregroundStyle(CinemaTheme.textSecondary)

            Text("فایل پس از دانلود به‌صورت رمزگذاری‌شده داخل حافظه امن اپلیکیشن ذخیره می‌شود و فقط درون Potterhead Player قابل پخش است.")
                .font(CinemaTheme.vazir(12))
                .foregroundStyle(CinemaTheme.textMuted)
                .lineSpacing(3)

            if isFetchingDownloads {
                HStack {
                    Spacer()
                    ProgressView().tint(env.accentColor)
                    Spacer()
                }
                .padding(.vertical, 24)
            } else if downloadOptions.isEmpty {
                Text("نسخه دانلود مستقیم برای این قسمت روی سرور فعال نیست.")
                    .font(CinemaTheme.vazir(13))
                    .foregroundStyle(CinemaTheme.statusWarn)
                    .padding(.vertical, 16)
            } else {
                ForEach(downloadOptions) { opt in
                    Button {
                        guard let title = detail?.title else { return }
                        env.downloads.enqueue(
                            title: title,
                            episode: ep,
                            option: opt,
                            subtitles: downloadSubtitles
                        )
                        downloadMessage = "دانلود «\(ep.titleFa)» با کیفیت \(opt.quality) آغاز شد."
                        downloadPickerEpisode = nil
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(opt.labelFa)
                                    .font(CinemaTheme.vazir(14, weight: .bold))
                                    .foregroundStyle(CinemaTheme.textPrimary)
                                HStack(spacing: 6) {
                                    Text(opt.quality)
                                    if let codec = opt.codec { Text("·"); Text(codec) }
                                    if let audio = opt.audioLabelFa { Text("·"); Text(audio) }
                                }
                                .font(CinemaTheme.vazir(11.5))
                                .foregroundStyle(CinemaTheme.textSecondary)
                            }
                            Spacer()
                            Text(Formatters.formatBytes(opt.sizeBytes))
                                .font(CinemaTheme.vazir(12, weight: .semibold))
                                .foregroundStyle(env.accentColor)
                                .monospacedDigit()
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(env.accentColor)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(CinemaTheme.surface))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(CinemaTheme.border, lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(24)
        .frame(width: 460)
        .background(CinemaTheme.slate)
    }

    private func load() async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            let res = try await env.api.fetchTitleDetail(slug: slug)
            detail = res
            selectedSeason = res.seasons.first?.seasonNumber ?? res.episodes.first?.seasonNumber
            savedInWatchlist = env.catalog.isSavedInWatchlist(titleId: res.title.id)
            if let check = try? await env.api.checkWatchlist(titleId: res.title.id) {
                savedInWatchlist = check.saved
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func prepareDownloads(for ep: EpisodeItem) async {
        isFetchingDownloads = true
        downloadOptions = []
        downloadSubtitles = []
        downloadPickerEpisode = ep
        defer { isFetchingDownloads = false }
        do {
            let watch = try await env.api.fetchEpisodeWatch(slug: ep.slug)
            downloadOptions = watch.downloads ?? []
            downloadSubtitles = watch.subtitles ?? []
        } catch {
            downloadOptions = []
        }
    }
}
