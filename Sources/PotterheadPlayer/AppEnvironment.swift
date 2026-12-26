import Foundation
import Observation
import PotterheadCore
import SwiftUI

enum AppDestination: Hashable {
    case title(slug: String)
    case person(slug: String)
    case character(slug: String)
}

enum SidebarSection: String, CaseIterable, Identifiable {
    case home
    case movies
    case series
    case extras
    case search
    case watchlist
    case downloads

    var id: String { rawValue }

    var labelFa: String {
        switch self {
        case .home: return "خانه"
        case .movies: return "فیلم‌ها"
        case .series: return "سریال‌ها"
        case .extras: return "ویژه و مستند"
        case .search: return "جست‌وجو"
        case .watchlist: return "لیست من"
        case .downloads: return "دانلودها"
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "house.fill"
        case .movies: return "film.fill"
        case .series: return "sparkles.tv.fill"
        case .extras: return "star.square.on.square.fill"
        case .search: return "magnifyingglass"
        case .watchlist: return "bookmark.fill"
        case .downloads: return "arrow.down.circle.fill"
        }
    }
}

enum ActivePlaybackRequest: Identifiable, Equatable {
    case online(episodeSlug: String, fallbackTitle: String)
    case offline(item: OfflineMediaItem)

    var id: String {
        switch self {
        case .online(let slug, _): return "online:\(slug)"
        case .offline(let item): return "offline:\(item.id)"
        }
    }
}

@MainActor
@Observable
final class AppEnvironment {
    let api: TVAPIClient
    let auth: AuthStore
    let catalog: CatalogStore
    let prefs: PlayerPreferences
    let vault: OfflineVault
    let downloads: DownloadManager
    let syncQueue: ProgressSyncQueue

    var selectedSection: SidebarSection = .home
    var navPath: [AppDestination] = []
    var activePlayback: ActivePlaybackRequest?
    var showProfileSheet = false

    init() {
        let client = TVAPIClient(baseURL: AppConfig.currentBaseURL())
        let prefs = PlayerPreferences()
        let auth = AuthStore(api: client)
        let catalog = CatalogStore(api: client)
        let secureStore = KeychainStore()
        let vault: OfflineVault
        do {
            vault = try OfflineVault(secureStore: secureStore)
        } catch {
            // Emergency fallback to a temporary in-memory key vault only if Keychain is completely locked
            let fallbackStore = InMemorySecureStore()
            vault = try! OfflineVault(secureStore: fallbackStore)
        }
        let downloads = DownloadManager(api: client, vault: vault)
        let syncQueue = ProgressSyncQueue(api: client)

        self.api = client
        self.prefs = prefs
        self.auth = auth
        self.catalog = catalog
        self.vault = vault
        self.downloads = downloads
        self.syncQueue = syncQueue
    }

    var accentColor: Color {
        CinemaTheme.accent(for: prefs.houseTheme)
    }

    func playOnline(slug: String, titleFa: String = "") {
        activePlayback = .online(episodeSlug: slug, fallbackTitle: titleFa)
    }

    func playOffline(_ item: OfflineMediaItem) {
        activePlayback = .offline(item: item)
    }

    func openTitle(slug: String) {
        navPath.append(.title(slug: slug))
    }

    func openPerson(slug: String) {
        navPath.append(.person(slug: slug))
    }

    func openCharacter(slug: String) {
        navPath.append(.character(slug: slug))
    }

    func updateDebugServerURL(_ raw: String) async {
        #if DEBUG
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            AppConfig.setDebugBaseURL(nil)
            api.setBaseURL(AppConfig.defaultBaseURL)
        } else if let valid = AppConfig.validatedServerURL(raw) {
            AppConfig.setDebugBaseURL(valid.absoluteString)
            api.setBaseURL(valid)
        }
        await catalog.loadHome()
        #endif
    }
}
