import PotterheadCore
import SwiftUI

struct MainShellView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        @Bindable var bindEnv = env
        HStack(spacing: 0) {
            sidebar
                .frame(width: 228)
                .background(CinemaTheme.slate)
                .overlay(alignment: .trailing) {
                    // RTL trailing edge is left side separating sidebar from content
                    Rectangle()
                        .fill(CinemaTheme.border.opacity(0.65))
                        .frame(width: 1)
                }

            NavigationStack(path: $bindEnv.navPath) {
                sectionRootView
                    .navigationDestination(for: AppDestination.self) { dest in
                        switch dest {
                        case .title(let slug):
                            TitleDetailView(slug: slug)
                        case .person(let slug):
                            PersonDetailView(slug: slug)
                        case .character(let slug):
                            CharacterDetailView(slug: slug)
                        }
                    }
                    .background(CinemaTheme.obsidian)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(CinemaTheme.obsidian)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Top window chrome spacer + Brand Header
            HStack(spacing: 11) {
                BrandCrest(size: 36, accent: env.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Potterhead")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(CinemaTheme.textPrimary)
                    Text("پلیر سینمایی مک")
                        .font(CinemaTheme.vazir(11, weight: .medium))
                        .foregroundStyle(env.accentColor)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 38)
            .padding(.bottom, 18)

            // Nav items
            ForEach(SidebarSection.allCases) { section in
                let isSelected = env.selectedSection == section && env.navPath.isEmpty
                Button {
                    env.selectedSection = section
                    env.navPath.removeAll()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: section.systemImage)
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 20)
                            .foregroundStyle(isSelected ? env.accentColor : CinemaTheme.textSecondary)

                        Text(section.labelFa)
                            .font(CinemaTheme.vazir(13.5, weight: isSelected ? .bold : .medium))
                            .foregroundStyle(isSelected ? CinemaTheme.textPrimary : CinemaTheme.textSecondary)

                        Spacer()

                        if section == .downloads {
                            let activeCount = env.downloads.tasks.filter { $0.state == .downloading || $0.state == .queued }.count
                            let offlineCount = env.vault.items.count
                            if activeCount > 0 {
                                BadgePill(text: PhoneUtils.toPersianDigits("\(activeCount)"), foreground: CinemaTheme.obsidian, background: env.accentColor, border: .clear)
                            } else if offlineCount > 0 {
                                Text(PhoneUtils.toPersianDigits("\(offlineCount)"))
                                    .font(CinemaTheme.vazir(11, weight: .medium))
                                    .foregroundStyle(CinemaTheme.textMuted)
                                    .monospacedDigit()
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(isSelected ? env.accentColor.opacity(0.14) : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(isSelected ? env.accentColor.opacity(0.35) : Color.clear, lineWidth: 0.8)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 10)
            }

            Spacer()

            // Offline banner pill inside sidebar
            if env.catalog.isOfflineBannerVisible {
                HStack(spacing: 6) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 11))
                    Text("حالت آفلاین فعال است")
                        .font(CinemaTheme.vazir(11, weight: .medium))
                }
                .foregroundStyle(CinemaTheme.statusWarn)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(CinemaTheme.statusWarn.opacity(0.12)))
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
            }

            Divider()
                .background(CinemaTheme.border.opacity(0.7))
                .padding(.horizontal, 12)

            // User profile button
            if let user = env.auth.currentUser {
                Button {
                    env.showProfileSheet = true
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(CinemaTheme.houseColor(user.house).opacity(0.22))
                                .frame(width: 34, height: 34)
                            Text(String(user.displayName.prefix(1)))
                                .font(CinemaTheme.vazir(14, weight: .bold))
                                .foregroundStyle(CinemaTheme.houseColor(user.house))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(user.displayName)
                                .font(CinemaTheme.vazir(13, weight: .semibold))
                                .foregroundStyle(CinemaTheme.textPrimary)
                                .lineLimit(1)
                            Text(user.house?.labelFa ?? env.prefs.houseTheme.labelFa)
                                .font(CinemaTheme.vazir(11))
                                .foregroundStyle(CinemaTheme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.textMuted)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(CinemaTheme.surface.opacity(0.55)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
            }
        }
    }

    @ViewBuilder
    private var sectionRootView: some View {
        switch env.selectedSection {
        case .home:
            HomeView()
        case .movies:
            CatalogGridView(mode: .movies)
        case .series:
            CatalogGridView(mode: .series)
        case .extras:
            CatalogGridView(mode: .extras)
        case .search:
            SearchView()
        case .watchlist:
            WatchlistView()
        case .downloads:
            DownloadsView()
        }
    }
}
