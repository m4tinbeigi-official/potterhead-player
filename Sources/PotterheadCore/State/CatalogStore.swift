import Foundation
import Observation

@MainActor
@Observable
public final class CatalogStore {
    public private(set) var home: HomeResponse?
    public private(set) var progressItems: [WatchProgressRecord] = []
    public private(set) var watchlistItems: [WatchlistRecord] = []
    public private(set) var isLoadingHome = false
    public private(set) var homeError: String?
    public private(set) var isOfflineBannerVisible = false

    public let api: TVAPIClient

    public init(api: TVAPIClient) {
        self.api = api
    }

    public func loadHome() async {
        isLoadingHome = true
        homeError = nil
        defer { isLoadingHome = false }

        do {
            let res = try await api.fetchHome()
            home = res
            isOfflineBannerVisible = false
            await refreshUserSync()
        } catch let err as TVAPIError {
            if case .networkUnavailable = err {
                isOfflineBannerVisible = true
            }
            homeError = err.localizedDescription
        } catch {
            homeError = error.localizedDescription
        }
    }

    public func refreshUserSync() async {
        guard api.token != nil else { return }
        async let progTask: ProgressListResponse? = try? api.fetchMyProgress()
        async let watchTask: WatchlistResponse? = try? api.fetchMyWatchlist()
        let (prog, watch) = await (progTask, watchTask)
        if let prog {
            progressItems = prog.items
        }
        if let watch {
            watchlistItems = watch.items
        }
    }

    public func isSavedInWatchlist(titleId: String) -> Bool {
        watchlistItems.contains { $0.titleId?.id == titleId }
    }

    public func toggleWatchlist(title: TitleItem) async -> Bool? {
        do {
            let res = try await api.toggleWatchlist(titleId: title.id)
            await refreshUserSync()
            return res.saved
        } catch {
            return nil
        }
    }

    public func clearUserData() {
        progressItems = []
        watchlistItems = []
    }
}
