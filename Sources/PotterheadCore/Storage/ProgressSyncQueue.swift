import Foundation

public struct PendingProgressUpdate: Codable, Sendable, Equatable {
    public let episodeId: String
    public let episodeSlug: String
    public let positionSec: Double
    public let durationSec: Double
    public let updatedAt: Date

    public init(episodeId: String, episodeSlug: String, positionSec: Double, durationSec: Double, updatedAt: Date = Date()) {
        self.episodeId = episodeId
        self.episodeSlug = episodeSlug
        self.positionSec = positionSec
        self.durationSec = durationSec
        self.updatedAt = updatedAt
    }
}

/// Offline-resilient watch progress queue. Persists latest position per episode locally
/// and flushes updates to `/api/me/progress` automatically whenever connected.
public actor ProgressSyncQueue {
    private let fileURL: URL
    private let api: TVAPIClient
    private var pending: [String: PendingProgressUpdate] = [:]
    private var isFlushing = false

    public init(
        api: TVAPIClient,
        storageURL: URL = AppConfig.applicationSupportDirectory().appendingPathComponent("progress_queue.json")
    ) {
        self.api = api
        self.fileURL = storageURL
        if let data = try? Data(contentsOf: storageURL),
           let decoded = try? JSONDecoder().decode([String: PendingProgressUpdate].self, from: data) {
            self.pending = decoded
        }
    }

    public func record(episodeId: String, episodeSlug: String, positionSec: Double, durationSec: Double) {
        let clampedPos = max(0, positionSec)
        let clampedDur = max(0, durationSec)
        pending[episodeId] = PendingProgressUpdate(
            episodeId: episodeId,
            episodeSlug: episodeSlug,
            positionSec: clampedPos,
            durationSec: clampedDur,
            updatedAt: Date()
        )
        persist()
    }

    public func localPosition(for episodeId: String) -> PendingProgressUpdate? {
        pending[episodeId]
    }

    public func pendingCount() -> Int {
        pending.count
    }

    @discardableResult
    public func flush() async -> Int {
        guard !isFlushing, api.token != nil, !pending.isEmpty else { return 0 }
        isFlushing = true
        defer { isFlushing = false }

        let snapshot = pending
        var syncedCount = 0

        for (episodeId, update) in snapshot {
            do {
                _ = try await api.saveProgress(
                    episodeId: update.episodeId,
                    positionSec: update.positionSec,
                    durationSec: update.durationSec
                )
                // Only clear if no newer local update arrived while awaiting network
                if let current = pending[episodeId], current.updatedAt <= update.updatedAt {
                    pending.removeValue(forKey: episodeId)
                }
                syncedCount += 1
            } catch {
                // Keep queued for next reconnect
                continue
            }
        }
        persist()
        return syncedCount
    }

    private func persist() {
        let parent = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(pending) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
