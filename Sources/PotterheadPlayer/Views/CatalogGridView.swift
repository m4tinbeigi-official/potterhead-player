import PotterheadCore
import SwiftUI

enum CatalogGridMode {
    case movies
    case series
    case extras

    var headingFa: String {
        switch self {
        case .movies: return "فیلم‌های سینمایی هری پاتر"
        case .series: return "سریال‌ها"
        case .extras: return "مستندها، پشت‌صحنه و ویژه‌برنامه‌ها"
        }
    }

    var filterTypes: [TitleType] {
        switch self {
        case .movies: return [.movie]
        case .series: return [.series]
        case .extras: return [.documentary, .bts, .special, .trailer]
        }
    }
}

struct CatalogGridView: View {
    @Environment(AppEnvironment.self) private var env
    let mode: CatalogGridMode

    @State private var items: [TitleItem] = []
    @State private var isLoading = false
    @State private var error: String?
    @State private var selectedExtraFilter: TitleType?

    private let columns = [
        GridItem(.adaptive(minimum: 168, maximum: 205), spacing: 20)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header bar
            HStack {
                Text(mode.headingFa)
                    .font(CinemaTheme.vazir(24, weight: .heavy))
                    .foregroundStyle(CinemaTheme.textPrimary)
                Spacer()
                if mode == .extras {
                    HStack(spacing: 8) {
                        filterChip(label: "همه", active: selectedExtraFilter == nil) {
                            selectedExtraFilter = nil
                        }
                        ForEach(mode.filterTypes, id: \.rawValue) { t in
                            filterChip(label: t.labelFa, active: selectedExtraFilter == t) {
                                selectedExtraFilter = t
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 36)
            .padding(.top, 36)
            .padding(.bottom, 20)

            if isLoading && items.isEmpty {
                LoadingView(message: "در حال بارگذاری لیست آثار...", accent: env.accentColor)
            } else if let error, items.isEmpty {
                ErrorStateView(message: error, retryAction: { Task { await load() } }, accent: env.accentColor)
            } else if filteredItems.isEmpty {
                EmptyStateView(
                    icon: mode == .movies ? "film" : "sparkles.tv",
                    title: "موردی یافت نشد",
                    subtitle: "هنوز اثری در این دسته‌بندی روی سرور منتشر نشده است.",
                    accent: env.accentColor
                )
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 24) {
                        ForEach(filteredItems) { item in
                            PosterCardView(title: item, baseURL: env.api.baseURL, accent: env.accentColor) {
                                env.openTitle(slug: item.slug)
                            }
                        }
                    }
                    .padding(.horizontal, 36)
                    .padding(.bottom, 40)
                }
            }
        }
        .background(CinemaTheme.obsidian)
        .task(id: mode.headingFa) {
            await load()
        }
    }

    private var filteredItems: [TitleItem] {
        if let f = selectedExtraFilter {
            return items.filter { $0.type == f.rawValue }
        }
        return items
    }

    private func filterChip(label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(CinemaTheme.vazir(12, weight: .semibold))
                .foregroundStyle(active ? CinemaTheme.obsidian : CinemaTheme.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(active ? env.accentColor : CinemaTheme.surface))
                .overlay(Capsule().strokeBorder(active ? Color.clear : CinemaTheme.border, lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            if mode.filterTypes.count == 1, let single = mode.filterTypes.first {
                let res = try await env.api.fetchTitles(type: single)
                items = res.items
            } else {
                let res = try await env.api.fetchTitles()
                let allowed = Set(mode.filterTypes.map(\.rawValue))
                items = res.items.filter { allowed.contains($0.type) }
            }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct SearchView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var query = ""
    @State private var result: SearchResponse?
    @State private var isSearching = false
    @State private var error: String?
    @State private var searchTask: Task<Void, Never>?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 14) {
                Text("جست‌وجو در دنیای جادوگری")
                    .font(CinemaTheme.vazir(24, weight: .heavy))
                    .foregroundStyle(CinemaTheme.textPrimary)

                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(env.accentColor)
                    TextField("نام فیلم، سریال، قسمت، بازیگر یا شخصیت...", text: $query)
                        .textFieldStyle(.plain)
                        .font(CinemaTheme.vazir(15))
                        .foregroundStyle(CinemaTheme.textPrimary)
                        .focused($isFocused)
                        .onChange(of: query) { _, newValue in
                            scheduleSearch(newValue)
                        }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            result = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(CinemaTheme.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                    if isSearching {
                        ProgressView().controlSize(.small).tint(env.accentColor)
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CinemaTheme.slate))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(isFocused ? env.accentColor : CinemaTheme.border, lineWidth: 1.2))
            }
            .padding(.horizontal, 36)
            .padding(.top, 36)

            if let error {
                ErrorStateView(message: error, retryAction: { scheduleSearch(query, immediate: true) }, accent: env.accentColor)
            } else if query.trimmingCharacters(in: .whitespaces).isEmpty {
                EmptyStateView(
                    icon: "magnifyingglass",
                    title: "در فیلم‌ها، سریال‌ها و شخصیت‌ها جست‌وجو کنید",
                    subtitle: "نام‌هایی مثل هری پاتر، هاگوارتز، اسنیپ یا دامبلدور را تایپ کنید.",
                    accent: env.accentColor
                )
            } else if let res = result {
                let isEmpty = res.titles.isEmpty && res.episodes.isEmpty && res.people.isEmpty && res.characters.isEmpty
                if isEmpty {
                    EmptyStateView(
                        icon: "sparkles",
                        title: "نتیجه‌ای یافت نشد",
                        subtitle: "عبارت «\(query)» با هیچ اثر یا شخصیتی مطابقت نداشت.",
                        accent: env.accentColor
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 28) {
                            if !res.titles.isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    subHeader("آثار")
                                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 155, maximum: 190), spacing: 18)], spacing: 20) {
                                        ForEach(res.titles) { item in
                                            PosterCardView(title: item, baseURL: env.api.baseURL, accent: env.accentColor) {
                                                env.openTitle(slug: item.slug)
                                            }
                                        }
                                    }
                                }
                            }

                            if !res.episodes.isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    subHeader("قسمت‌ها")
                                    ForEach(res.episodes) { ep in
                                        Button {
                                            env.playOnline(slug: ep.slug, titleFa: ep.titleFa)
                                        } label: {
                                            HStack(spacing: 14) {
                                                RemoteArtworkView(
                                                    url: AppConfig.resolveMediaURL(ep.stillLocal ?? ep.titleRef?.posterLocal, baseURL: env.api.baseURL),
                                                    fallbackTitle: ep.titleFa,
                                                    cornerRadius: 8
                                                )
                                                .frame(width: 112, height: 64)
                                                VStack(alignment: .leading, spacing: 4) {
                                                    Text(ep.titleFa)
                                                        .font(CinemaTheme.vazir(14, weight: .bold))
                                                        .foregroundStyle(CinemaTheme.textPrimary)
                                                    HStack(spacing: 6) {
                                                        if let t = ep.titleRef?.titleFa { Text(t); Text("·") }
                                                        Text(ep.codeLabel).monospacedDigit()
                                                    }
                                                    .font(CinemaTheme.vazir(12))
                                                    .foregroundStyle(CinemaTheme.textSecondary)
                                                }
                                                Spacer()
                                                Image(systemName: "play.circle.fill")
                                                    .font(.system(size: 22))
                                                    .foregroundStyle(env.accentColor)
                                            }
                                            .padding(10)
                                            .background(RoundedRectangle(cornerRadius: 10).fill(CinemaTheme.slate))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            if !res.characters.isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    subHeader("شخصیت‌ها")
                                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 260), spacing: 14)], spacing: 14) {
                                        ForEach(res.characters) { ch in
                                            Button { env.openCharacter(slug: ch.slug) } label: {
                                                HStack(spacing: 12) {
                                                    RemoteArtworkView(
                                                        url: AppConfig.resolveMediaURL(ch.avatarLocal, baseURL: env.api.baseURL),
                                                        fallbackTitle: ch.nameFa,
                                                        cornerRadius: 24
                                                    )
                                                    .frame(width: 48, height: 48)
                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text(ch.nameFa).font(CinemaTheme.vazir(13, weight: .bold)).foregroundStyle(CinemaTheme.textPrimary)
                                                        if let hk = ch.houseKey {
                                                            Text(hk.labelFa).font(CinemaTheme.vazir(11)).foregroundStyle(CinemaTheme.houseColor(hk))
                                                        }
                                                    }
                                                    Spacer()
                                                }
                                                .padding(10)
                                                .background(RoundedRectangle(cornerRadius: 10).fill(CinemaTheme.slate))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }

                            if !res.people.isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    subHeader("بازیگران و عوامل")
                                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 260), spacing: 14)], spacing: 14) {
                                        ForEach(res.people) { p in
                                            Button { env.openPerson(slug: p.slug) } label: {
                                                HStack(spacing: 12) {
                                                    RemoteArtworkView(
                                                        url: AppConfig.resolveMediaURL(p.profileLocal, baseURL: env.api.baseURL),
                                                        fallbackTitle: p.nameFa,
                                                        cornerRadius: 24
                                                    )
                                                    .frame(width: 48, height: 48)
                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text(p.nameFa).font(CinemaTheme.vazir(13, weight: .bold)).foregroundStyle(CinemaTheme.textPrimary)
                                                        if let en = p.nameEn, !en.isEmpty {
                                                            Text(en).font(.system(size: 11)).foregroundStyle(CinemaTheme.textSecondary).lineLimit(1)
                                                        }
                                                    }
                                                    Spacer()
                                                }
                                                .padding(10)
                                                .background(RoundedRectangle(cornerRadius: 10).fill(CinemaTheme.slate))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 36)
                        .padding(.bottom, 40)
                    }
                }
            }
        }
        .background(CinemaTheme.obsidian)
        .onAppear { isFocused = true }
    }

    private func subHeader(_ text: String) -> some View {
        Text(text)
            .font(CinemaTheme.vazir(16, weight: .bold))
            .foregroundStyle(env.accentColor)
    }

    private func scheduleSearch(_ text: String, immediate: Bool = false) {
        searchTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            result = nil
            error = nil
            isSearching = false
            return
        }
        searchTask = Task {
            if !immediate {
                try? await Task.sleep(for: .milliseconds(320))
            }
            if Task.isCancelled { return }
            isSearching = true
            error = nil
            defer { isSearching = false }
            do {
                let res = try await env.api.search(query: trimmed)
                if !Task.isCancelled { result = res }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}
