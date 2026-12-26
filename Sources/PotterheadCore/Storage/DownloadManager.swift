import Foundation
import Observation

public enum DownloadTaskState: String, Codable, Sendable {
    case queued
    case downloading
    case paused
    case failed
    case completed
}

public struct DownloadTaskRecord: Codable, Sendable, Identifiable, Equatable {
    public let id: String                  // "\(episodeId)-\(downloadId)"
    public let episodeId: String
    public let episodeSlug: String
    public let titleId: String
    public let titleSlug: String
    public let titleFa: String
    public let episodeTitleFa: String
    public let seasonNumber: Int
    public let episodeNumber: Int
    public let downloadId: String
    public let qualityLabelFa: String
    public let quality: String
    public var downloadUrl: String
    public var expiresAt: Int64
    public let expectedSizeBytes: Int64
    public let durationSec: Double
    public let artworkUrl: String?
    public let subtitles: [SubtitleItem]
    public let markers: EpisodeMarkers?
    public let partFilename: String
    public var bytesDownloaded: Int64
    public var state: DownloadTaskState
    public var errorMessage: String?

    public var progressFraction: Double {
        guard expectedSizeBytes > 0 else { return 0 }
        return min(1, max(0, Double(bytesDownloaded) / Double(expectedSizeBytes)))
    }

    public var codeLabel: String {
        String(format: "S%02dE%02d", seasonNumber, episodeNumber)
    }
}

/// Manages pause/resume HTTP Range downloads streamed directly into chunked AES-256-GCM encrypted files
/// in `OfflineVault`. Automatically refreshes expired `secure_link` URLs before resuming.
@MainActor
@Observable
public final class DownloadManager {
    public private(set) var tasks: [DownloadTaskRecord] = []

    private let api: TVAPIClient
    private let vault: OfflineVault
    private let queueFileURL: URL
    private let urlSession: URLSession
    private var runningTasks: [String: Task<Void, Never>] = [:]

    public init(
        api: TVAPIClient,
        vault: OfflineVault,
        urlSession: URLSession = .shared
    ) {
        self.api = api
        self.vault = vault
        self.urlSession = urlSession
        self.queueFileURL = vault.rootDirectory.appendingPathComponent("download_queue.json")
        loadQueue()
    }

    public func activeTask(forEpisodeId episodeId: String) -> DownloadTaskRecord? {
        tasks.first { $0.episodeId == episodeId && $0.state != .completed }
    }

    public func enqueue(
        title: TitleItem,
        episode: EpisodeItem,
        option: DownloadOption,
        subtitles: [SubtitleItem]
    ) {
        let id = "\(episode.id)-\(option.id)"
        if vault.isDownloaded(episodeId: episode.id) {
            return
        }
        if let existingIdx = tasks.firstIndex(where: { $0.id == id }) {
            if tasks[existingIdx].state == .paused || tasks[existingIdx].state == .failed {
                resume(taskId: id)
            }
            return
        }

        let safeHash = id.replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        let record = DownloadTaskRecord(
            id: id,
            episodeId: episode.id,
            episodeSlug: episode.slug,
            titleId: title.id,
            titleSlug: title.slug,
            titleFa: title.titleFa,
            episodeTitleFa: episode.titleFa,
            seasonNumber: episode.seasonNumber,
            episodeNumber: episode.episodeNumber,
            downloadId: option.id,
            qualityLabelFa: option.labelFa,
            quality: option.quality,
            downloadUrl: option.downloadUrl,
            expiresAt: option.expiresAt ?? 0,
            expectedSizeBytes: option.sizeBytes,
            durationSec: episode.runtimeSec ?? 0,
            artworkUrl: episode.stillLocal ?? title.backdropLocal ?? title.posterLocal,
            subtitles: subtitles,
            markers: episode.markers,
            partFilename: "\(safeHash).phv.part",
            bytesDownloaded: 0,
            state: .queued,
            errorMessage: nil
        )
        tasks.insert(record, at: 0)
        persistQueue()
        startDownload(taskId: id)
    }

    public func pause(taskId: String) {
        runningTasks[taskId]?.cancel()
        runningTasks.removeValue(forKey: taskId)
        guard let idx = tasks.firstIndex(where: { $0.id == taskId }) else { return }
        tasks[idx].state = .paused
        persistQueue()
    }

    public func resume(taskId: String) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskId }) else { return }
        tasks[idx].errorMessage = nil
        tasks[idx].state = .queued
        persistQueue()
        startDownload(taskId: taskId)
    }

    public func cancelAndRemove(taskId: String) {
        runningTasks[taskId]?.cancel()
        runningTasks.removeValue(forKey: taskId)
        if let idx = tasks.firstIndex(where: { $0.id == taskId }) {
            let partURL = vault.fileURL(for: tasks[idx].partFilename)
            try? FileManager.default.removeItem(at: partURL)
            tasks.remove(at: idx)
            persistQueue()
        }
    }

    private func startDownload(taskId: String) {
        guard runningTasks[taskId] == nil else { return }
        let task = Task { [weak self] in
            guard let self else { return }
            await self.runDownload(taskId: taskId)
        }
        runningTasks[taskId] = task
    }

    private func runDownload(taskId: String) async {
        defer { runningTasks.removeValue(forKey: taskId) }
        guard let idx = tasks.firstIndex(where: { $0.id == taskId }) else { return }
        tasks[idx].state = .downloading
        tasks[idx].errorMessage = nil
        persistQueue()

        do {
            var record = tasks[idx]
            let nowUnix = Int64(Date().timeIntervalSince1970)
            if record.expiresAt > 0 && record.expiresAt - nowUnix < 90 {
                record = try await refreshSignedLink(record)
            }

            guard let url = api.resolveURL(record.downloadUrl) else {
                throw TVAPIError.invalidURL
            }

            let partURL = vault.fileURL(for: record.partFilename)
            let chunkSize = Int(VaultHeader.defaultChunkSize)
            let writer = try VaultFileWriter(
                fileURL: partURL,
                key: vault.key,
                expectedPlaintextSize: UInt64(max(0, record.expectedSizeBytes)),
                chunkSize: UInt32(chunkSize)
            )
            defer { writer.close() }

            let startOffset = writer.committedPlaintextBytes
            updateProgress(taskId: taskId, bytes: Int64(startOffset))

            var streamResult = try await openChunkStream(url: url, fromByte: startOffset)
            if streamResult.statusCode == 403 || streamResult.statusCode == 410 {
                streamResult.cancel()
                record = try await refreshSignedLink(record)
                guard let refreshedURL = api.resolveURL(record.downloadUrl) else {
                    throw TVAPIError.invalidURL
                }
                streamResult = try await openChunkStream(url: refreshedURL, fromByte: startOffset)
            }

            guard streamResult.statusCode == 200 || streamResult.statusCode == 206 else {
                let status = streamResult.statusCode
                streamResult.cancel()
                throw TVAPIError.serverError(statusCode: status, message: "دانلود ناموفق بود (کد \(status)).")
            }

            // If server ignored Range and returned 200 from byte 0 while we had committed chunks, restart cleanly.
            var activeWriter = writer
            if streamResult.statusCode == 200 && startOffset > 0 {
                writer.close()
                try? FileManager.default.removeItem(at: partURL)
                activeWriter = try VaultFileWriter(
                    fileURL: partURL,
                    key: vault.key,
                    expectedPlaintextSize: UInt64(max(0, record.expectedSizeBytes)),
                    chunkSize: UInt32(chunkSize)
                )
            }

            var expectedTotal = UInt64(max(0, record.expectedSizeBytes))
            if expectedTotal == 0, streamResult.expectedContentLength > 0 {
                expectedTotal = UInt64(streamResult.expectedContentLength) + (streamResult.statusCode == 206 ? startOffset : 0)
            }

            var buffer = Data()
            buffer.reserveCapacity(chunkSize + 262_144)
            var totalWritten = activeWriter.committedPlaintextBytes
            var lastUIUpdate = Date()

            for try await chunkData in streamResult.chunks {
                if Task.isCancelled {
                    streamResult.cancel()
                    activeWriter.close()
                    return
                }
                buffer.append(chunkData)
                while buffer.count >= chunkSize {
                    let fullChunk = Data(buffer.prefix(chunkSize))
                    try activeWriter.writeChunk(fullChunk)
                    buffer.removeFirst(chunkSize)
                    totalWritten += UInt64(chunkSize)
                }
                if Date().timeIntervalSince(lastUIUpdate) > 0.15 {
                    updateProgress(taskId: taskId, bytes: Int64(totalWritten + UInt64(buffer.count)))
                    lastUIUpdate = Date()
                }
            }

            if !buffer.isEmpty {
                let tailLen = UInt64(buffer.count)
                try activeWriter.writeChunk(buffer)
                totalWritten += tailLen
                buffer.removeAll()
            }

            try activeWriter.finalize(actualPlaintextSize: expectedTotal > 0 ? expectedTotal : totalWritten)

            // Rename finalized encrypted file into vault media directory
            let finalFilename = record.partFilename.replacingOccurrences(of: ".part", with: "")
            let finalURL = vault.fileURL(for: finalFilename)
            let fm = FileManager.default
            try? fm.removeItem(at: finalURL)
            try fm.moveItem(at: partURL, to: finalURL)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: finalURL.path)

            // Cache subtitles & artwork encrypted inside vault too
            var offlineSubs: [OfflineSubtitleAsset] = []
            for sub in record.subtitles {
                guard let subURL = api.resolveURL(sub.url),
                      let subData = try? await api.fetchRawData(from: subURL) else { continue }
                let encSubName = "\(finalFilename).sub-\(sub.id).phv"
                try? vault.saveEncryptedBlob(subData, filename: encSubName)
                offlineSubs.append(OfflineSubtitleAsset(
                    id: sub.id,
                    lang: sub.lang,
                    labelFa: sub.labelFa,
                    encryptedFilename: encSubName,
                    offsetMs: sub.offsetMs ?? 0,
                    isDefault: sub.isDefault ?? false
                ))
            }

            var encArtName: String?
            if let artRaw = record.artworkUrl,
               let artURL = api.resolveURL(artRaw),
               let artData = try? await api.fetchRawData(from: artURL) {
                let name = "\(finalFilename).art.phv"
                try? vault.saveEncryptedBlob(artData, filename: name)
                encArtName = name
            }

            let mediaItem = OfflineMediaItem(
                id: record.id,
                episodeId: record.episodeId,
                episodeSlug: record.episodeSlug,
                titleId: record.titleId,
                titleSlug: record.titleSlug,
                titleFa: record.titleFa,
                episodeTitleFa: record.episodeTitleFa,
                seasonNumber: record.seasonNumber,
                episodeNumber: record.episodeNumber,
                downloadId: record.downloadId,
                qualityLabelFa: record.qualityLabelFa,
                quality: record.quality,
                durationSec: record.durationSec,
                sizeBytes: Int64(totalWritten),
                encryptedVideoFilename: finalFilename,
                encryptedArtworkFilename: encArtName,
                subtitles: offlineSubs,
                markers: record.markers,
                lastPositionSec: 0,
                downloadedAt: Date()
            )
            vault.saveItem(mediaItem)

            tasks.removeAll { $0.id == taskId }
            persistQueue()
        } catch is CancellationError {
            // Handled by pause/cancel
        } catch {
            if let idx = tasks.firstIndex(where: { $0.id == taskId }) {
                tasks[idx].state = .failed
                tasks[idx].errorMessage = error.localizedDescription
                persistQueue()
            }
        }
    }

    private func openChunkStream(url: URL, fromByte: UInt64) async throws -> ChunkedHTTPStream {
        var req = URLRequest(url: url, timeoutInterval: 60)
        req.setValue("PotterheadPlayer-macOS/1.0", forHTTPHeaderField: "User-Agent")
        if fromByte > 0 {
            req.setValue("bytes=\(fromByte)-", forHTTPHeaderField: "Range")
        }
        return try await ChunkedHTTPStream.start(request: req, configuration: urlSession.configuration)
    }

    private func refreshSignedLink(_ record: DownloadTaskRecord) async throws -> DownloadTaskRecord {
        let refreshed = try await api.refreshDownloadLink(episodeId: record.episodeId, downloadId: record.downloadId)
        var updated = record
        updated.downloadUrl = refreshed.downloadUrl
        updated.expiresAt = refreshed.expiresAt ?? 0
        if let idx = tasks.firstIndex(where: { $0.id == record.id }) {
            tasks[idx] = updated
            persistQueue()
        }
        return updated
    }

    private func updateProgress(taskId: String, bytes: Int64) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskId }) else { return }
        tasks[idx].bytesDownloaded = bytes
    }

    private func loadQueue() {
        guard let data = try? Data(contentsOf: queueFileURL),
              var decoded = try? JSONDecoder().decode([DownloadTaskRecord].self, from: data) else {
            tasks = []
            return
        }
        for i in decoded.indices where decoded[i].state == .downloading || decoded[i].state == .queued {
            decoded[i].state = .paused
        }
        tasks = decoded
    }

    private func persistQueue() {
        if let data = try? JSONEncoder().encode(tasks) {
            try? data.write(to: queueFileURL, options: .atomic)
        }
    }
}

/// High-throughput chunked HTTP stream backed by `URLSessionDataDelegate` so downloads
/// run at full socket speed (not byte-by-byte async iteration).
private final class ChunkedHTTPStream: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    let statusCode: Int
    let expectedContentLength: Int64
    let chunks: AsyncThrowingStream<Data, Error>

    private let task: URLSessionDataTask
    private let session: URLSession

    private init(
        statusCode: Int,
        expectedContentLength: Int64,
        chunks: AsyncThrowingStream<Data, Error>,
        task: URLSessionDataTask,
        session: URLSession
    ) {
        self.statusCode = statusCode
        self.expectedContentLength = expectedContentLength
        self.chunks = chunks
        self.task = task
        self.session = session
        super.init()
    }

    func cancel() {
        task.cancel()
        session.invalidateAndCancel()
    }

    static func start(request: URLRequest, configuration: URLSessionConfiguration) async throws -> ChunkedHTTPStream {
        try await withCheckedThrowingContinuation { (responseCont: CheckedContinuation<ChunkedHTTPStream, Error>) in
            final class Coordinator: NSObject, URLSessionDataDelegate, @unchecked Sendable {
                var responseCont: CheckedContinuation<ChunkedHTTPStream, Error>?
                var chunkCont: AsyncThrowingStream<Data, Error>.Continuation?
                var session: URLSession?

                func urlSession(
                    _ session: URLSession,
                    dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
                ) {
                    let http = response as? HTTPURLResponse
                    let status = http?.statusCode ?? 0
                    let length = http?.expectedContentLength ?? -1

                    var localCont: AsyncThrowingStream<Data, Error>.Continuation?
                    let stream = AsyncThrowingStream<Data, Error> { cont in
                        localCont = cont
                    }
                    self.chunkCont = localCont
                    let handle = ChunkedHTTPStream(
                        statusCode: status,
                        expectedContentLength: length,
                        chunks: stream,
                        task: dataTask,
                        session: session
                    )
                    responseCont?.resume(returning: handle)
                    responseCont = nil
                    completionHandler(.allow)
                }

                func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
                    chunkCont?.yield(data)
                }

                func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
                    if let error {
                        if let rc = responseCont {
                            responseCont = nil
                            rc.resume(throwing: error)
                        } else {
                            chunkCont?.finish(throwing: error)
                        }
                    } else {
                        chunkCont?.finish()
                    }
                    chunkCont?.finish()
                    chunkCont = nil
                    self.session = nil
                    session.finishTasksAndInvalidate()
                }
            }

            let coord = Coordinator()
            coord.responseCont = responseCont
            let session = URLSession(configuration: configuration, delegate: coord, delegateQueue: nil)
            coord.session = session
            let task = session.dataTask(with: request)
            task.resume()
        }
    }
}
