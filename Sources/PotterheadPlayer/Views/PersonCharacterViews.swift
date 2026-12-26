import PotterheadCore
import SwiftUI

struct PersonDetailView: View {
    @Environment(AppEnvironment.self) private var env
    let slug: String

    @State private var detail: PersonDetailResponse?
    @State private var isLoading = true
    @State private var error: String?

    var body: some View {
        Group {
            if isLoading {
                LoadingView(message: "در حال بارگذاری اطلاعات هنرمند...", accent: env.accentColor)
            } else if let error, detail == nil {
                ErrorStateView(message: error, retryAction: { Task { await load() } }, accent: env.accentColor)
            } else if let detail {
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        HStack(alignment: .top, spacing: 24) {
                            RemoteArtworkView(
                                url: AppConfig.resolveMediaURL(detail.person.profileLocal, baseURL: env.api.baseURL),
                                fallbackTitle: detail.person.nameFa,
                                cornerRadius: 14
                            )
                            .frame(width: 180, height: 240)
                            VStack(alignment: .leading, spacing: 10) {
                                Text(detail.person.nameFa)
                                    .font(CinemaTheme.vazir(28, weight: .heavy))
                                    .foregroundStyle(CinemaTheme.textPrimary)
                                if let en = detail.person.nameEn, !en.isEmpty {
                                    Text(en)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(env.accentColor)
                                        .environment(\.layoutDirection, .leftToRight)
                                }
                                if let place = detail.person.birthPlace, !place.isEmpty {
                                    Text("زادگاه: \(place)")
                                        .font(CinemaTheme.vazir(13))
                                        .foregroundStyle(CinemaTheme.textSecondary)
                                }
                                if let bio = detail.person.biographyFa, !bio.isEmpty {
                                    Text(bio)
                                        .font(CinemaTheme.vazir(13.5))
                                        .foregroundStyle(CinemaTheme.textPrimary.opacity(0.88))
                                        .lineSpacing(5)
                                }
                            }
                            Spacer()
                        }

                        if !detail.credits.isEmpty {
                            Text("آثار و نقش‌ها")
                                .font(CinemaTheme.vazir(18, weight: .bold))
                                .foregroundStyle(CinemaTheme.textPrimary)
                            LazyVStack(spacing: 10) {
                                ForEach(detail.credits) { c in
                                    Button {
                                        if let tSlug = c.titleId?.slug {
                                            env.openTitle(slug: tSlug)
                                        }
                                    } label: {
                                        HStack(spacing: 12) {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(c.titleId?.titleFa ?? "")
                                                    .font(CinemaTheme.vazir(14, weight: .bold))
                                                    .foregroundStyle(CinemaTheme.textPrimary)
                                                Text(c.characterId?.nameFa ?? c.roleFa ?? c.jobFa ?? "")
                                                    .font(CinemaTheme.vazir(12))
                                                    .foregroundStyle(CinemaTheme.textSecondary)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.left")
                                                .foregroundStyle(CinemaTheme.textMuted)
                                        }
                                        .padding(14)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(CinemaTheme.slate))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(36)
                }
            }
        }
        .background(CinemaTheme.obsidian)
        .task(id: slug) { await load() }
    }

    private func load() async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            detail = try await env.api.fetchPersonDetail(slug: slug)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct CharacterDetailView: View {
    @Environment(AppEnvironment.self) private var env
    let slug: String

    @State private var detail: CharacterDetailResponse?
    @State private var isLoading = true
    @State private var error: String?

    var body: some View {
        Group {
            if isLoading {
                LoadingView(message: "در حال بارگذاری اطلاعات شخصیت...", accent: env.accentColor)
            } else if let error, detail == nil {
                ErrorStateView(message: error, retryAction: { Task { await load() } }, accent: env.accentColor)
            } else if let detail {
                let ch = detail.character
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        HStack(alignment: .top, spacing: 24) {
                            RemoteArtworkView(
                                url: AppConfig.resolveMediaURL(ch.avatarLocal, baseURL: env.api.baseURL),
                                fallbackTitle: ch.nameFa,
                                cornerRadius: 14
                            )
                            .frame(width: 180, height: 240)

                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 8) {
                                    Text(ch.nameFa)
                                        .font(CinemaTheme.vazir(28, weight: .heavy))
                                        .foregroundStyle(CinemaTheme.textPrimary)
                                    if let hk = ch.houseKey {
                                        BadgePill(
                                            text: hk.labelFa,
                                            foreground: CinemaTheme.obsidian,
                                            background: CinemaTheme.houseColor(hk),
                                            border: .clear
                                        )
                                    }
                                }
                                if let en = ch.nameEn, !en.isEmpty {
                                    Text(en)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(env.accentColor)
                                        .environment(\.layoutDirection, .leftToRight)
                                }
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180))], alignment: .leading, spacing: 10) {
                                    if let wand = ch.wandFa, !wand.isEmpty {
                                        infoTile(label: "چوبدستی", value: wand)
                                    }
                                    if let pat = ch.patronusFa, !pat.isEmpty {
                                        infoTile(label: "پاترونوس", value: pat)
                                    }
                                    if let blood = ch.bloodStatusFa, !blood.isEmpty {
                                        infoTile(label: "اصالت", value: blood)
                                    }
                                    if let species = ch.speciesFa, !species.isEmpty {
                                        infoTile(label: "گونه", value: species)
                                    }
                                }
                                if let bio = ch.bioFa, !bio.isEmpty {
                                    Text(bio)
                                        .font(CinemaTheme.vazir(13.5))
                                        .foregroundStyle(CinemaTheme.textPrimary.opacity(0.88))
                                        .lineSpacing(5)
                                        .padding(.top, 4)
                                }
                            }
                            Spacer()
                        }

                        if let compare = ch.bookVsFilmVsSeriesFa, !compare.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("مقایسه کتاب، فیلم و سریال")
                                    .font(CinemaTheme.vazir(16, weight: .bold))
                                    .foregroundStyle(env.accentColor)
                                Text(compare)
                                    .font(CinemaTheme.vazir(13))
                                    .foregroundStyle(CinemaTheme.textSecondary)
                                    .lineSpacing(5)
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 12).fill(CinemaTheme.slate))
                        }
                    }
                    .padding(36)
                }
            }
        }
        .background(CinemaTheme.obsidian)
        .task(id: slug) { await load() }
    }

    private func infoTile(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(CinemaTheme.vazir(11)).foregroundStyle(CinemaTheme.textMuted)
            Text(value).font(CinemaTheme.vazir(12.5, weight: .semibold)).foregroundStyle(CinemaTheme.textPrimary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(CinemaTheme.slate))
    }

    private func load() async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            detail = try await env.api.fetchCharacterDetail(slug: slug)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
