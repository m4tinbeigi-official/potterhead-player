import CryptoKit
import Foundation
import Network
import Observation

public struct OfflineSubtitleAsset: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let lang: String
    public let labelFa: String
    public let encryptedFilename: String
    public let offsetMs: Int
    public let isDefault: Bool
}

public struct OfflineMediaItem: Codable, Sendable, Identifiable, Equatable {
    public let id: String                 // episodeId + "-" + downloadId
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
    public let durationSec: Double
    public let sizeBytes: Int64
    public let encryptedVideoFilename: String
    public let encryptedArtworkFilename: String?
    public let subtitles: [OfflineSubtitleAsset]
    public let markers: EpisodeMarkers?
    public var lastPositionSec: Double
    public let downloadedAt: Date

    public var codeLabel: String {
        String(format: "S%02dE%02d", seasonNumber, episodeNumber)
    }
}

/// Encrypted offline media vault + local authenticated HTTP Range loopback server
/// so AVPlayer streams decrypted AES-256-GCM chunks straight from RAM with instant seeking
/// and zero unencrypted video files ever written to disk.
@MainActor
@Observable
public final class OfflineVault {
    public private(set) var items: [OfflineMediaItem] = []
    public private(set) var totalBytesUsed: Int64 = 0
    public private(set) var loopbackPort: UInt16?

    public let rootDirectory: URL
    private let mediaDirectory: URL
    private let manifestURL: URL
    private let masterKey: SymmetricKey
    private let sessionToken: String
    private var listener: NWListener?
    private let serverQueue = DispatchQueue(label: "ir.potterhead.player.vault.loopback", qos: .userInitiated)
    private let pathRegistry = VaultPathRegistry()

    public init(
        rootDirectory: URL = AppConfig.applicationSupportDirectory().appendingPathComponent("Vault", isDirectory: true),
        secureStore: SecureStore = KeychainStore()
    ) throws {
        self.rootDirectory = rootDirectory
        self.mediaDirectory = rootDirectory.appendingPathComponent("media", isDirectory: true)
        self.manifestURL = rootDirectory.appendingPathComponent("manifest.json")
        self.masterKey = try VaultCrypto.loadOrCreateMasterKey(store: secureStore)
        self.sessionToken = VaultCrypto.randomNoncePrefix().map { String(format: "%02x", $0) }.joined()
            + VaultCrypto.randomNoncePrefix().map { String(format: "%02x", $0) }.joined()

        let fm = FileManager.default
        try fm.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: rootDirectory.path)
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: mediaDirectory.path)

        loadManifest()
        syncRegistry()
        recomputeTotalBytes()
    }

    public var key: SymmetricKey { masterKey }

    public func fileURL(for filename: String) -> URL {
        mediaDirectory.appendingPathComponent(filename)
    }

    public func item(forEpisodeId episodeId: String) -> OfflineMediaItem? {
        items.first { $0.episodeId == episodeId }
    }

    public func item(forEpisodeSlug slug: String) -> OfflineMediaItem? {
        items.first { $0.episodeSlug == slug }
    }

    public func isDownloaded(episodeId: String) -> Bool {
        item(forEpisodeId: episodeId) != nil
    }

    public func saveItem(_ item: OfflineMediaItem) {
        items.removeAll { $0.id == item.id || $0.episodeId == item.episodeId }
        items.insert(item, at: 0)
        persistManifest()
        syncRegistry()
        recomputeTotalBytes()
    }

    public func updateLastPosition(episodeId: String, positionSec: Double) {
        guard let idx = items.firstIndex(where: { $0.episodeId == episodeId }) else { return }
        items[idx].lastPositionSec = max(0, positionSec)
        persistManifest()
    }

    public func deleteItem(_ item: OfflineMediaItem) {
        let fm = FileManager.default
        try? fm.removeItem(at: fileURL(for: item.encryptedVideoFilename))
        if let art = item.encryptedArtworkFilename {
            try? fm.removeItem(at: fileURL(for: art))
        }
        for sub in item.subtitles {
            try? fm.removeItem(at: fileURL(for: sub.encryptedFilename))
        }
        items.removeAll { $0.id == item.id }
        persistManifest()
        syncRegistry()
        recomputeTotalBytes()
    }

    public func saveEncryptedBlob(_ plaintext: Data, filename: String) throws {
        let encrypted = try VaultCrypto.encryptData(plaintext, key: masterKey)
        let url = fileURL(for: filename)
        try encrypted.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    public func loadDecryptedBlob(filename: String) throws -> Data {
        let encrypted = try Data(contentsOf: fileURL(for: filename))
        return try VaultCrypto.decryptData(encrypted, key: masterKey)
    }

    public func loadSubtitleText(_ sub: OfflineSubtitleAsset) -> String? {
        guard let data = try? loadDecryptedBlob(filename: sub.encryptedFilename) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func loadArtworkData(_ item: OfflineMediaItem) -> Data? {
        guard let art = item.encryptedArtworkFilename else { return nil }
        return try? loadDecryptedBlob(filename: art)
    }

    // MARK: - Loopback HTTP Range Server (127.0.0.1 only)

    public func playbackURL(for item: OfflineMediaItem) async throws -> URL {
        let port = try await ensureLoopbackServerStarted()
        let encodedId = item.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? item.id
        guard let url = URL(string: "http://127.0.0.1:\(port)/vault/\(sessionToken)/\(encodedId).mp4") else {
            throw VaultCryptoError.ioError("ساخت آدرس پخش آفلاین ناموفق بود.")
        }
        return url
    }

    public func stopLoopbackServer() {
        listener?.cancel()
        listener = nil
        loopbackPort = nil
    }

    public func ensureLoopbackServerStarted() async throws -> UInt16 {
        if let port = loopbackPort, listener != nil {
            return port
        }

        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        let newListener = try NWListener(using: params)
        self.listener = newListener

        let expectedPrefix = "/vault/\(sessionToken)/"
        let keyCopy = self.masterKey
        let registry = self.pathRegistry

        return try await withCheckedThrowingContinuation { continuation in
            let once = OnceFlag()
            newListener.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    if let p = newListener.port?.rawValue, once.tryClaim() {
                        Task { @MainActor in
                            self?.loopbackPort = p
                            continuation.resume(returning: p)
                        }
                    }
                case .failed(let err):
                    if once.tryClaim() {
                        continuation.resume(throwing: err)
                    }
                default:
                    break
                }
            }
            newListener.newConnectionHandler = { [weak self] conn in
                guard let self else { conn.cancel(); return }
                self.handleConnection(conn, expectedPrefix: expectedPrefix, key: keyCopy, registry: registry)
            }
            newListener.start(queue: serverQueue)
        }
    }

    private nonisolated func handleConnection(_ connection: NWConnection, expectedPrefix: String, key: SymmetricKey, registry: VaultPathRegistry) {
        connection.start(queue: serverQueue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
            guard let self, let data, !data.isEmpty, error == nil else {
                connection.cancel()
                return
            }
            self.processHTTPRequest(data: data, connection: connection, expectedPrefix: expectedPrefix, key: key, registry: registry)
            if isComplete {
                // Response sending closes connection once complete
            }
        }
    }

    private nonisolated func processHTTPRequest(data: Data, connection: NWConnection, expectedPrefix: String, key: SymmetricKey, registry: VaultPathRegistry) {
        guard let requestString = String(data: data, encoding: .utf8) else {
            sendSimple(connection, status: "400 Bad Request")
            return
        }
        let lines = requestString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            sendSimple(connection, status: "400 Bad Request")
            return
        }
        let parts = requestLine.components(separatedBy: " ")
        guard parts.count >= 2 else {
            sendSimple(connection, status: "400 Bad Request")
            return
        }
        let method = parts[0].uppercased()
        let rawTarget = parts[1].components(separatedBy: "?").first ?? parts[1]

        guard method == "GET" || method == "HEAD" else {
            sendSimple(connection, status: "405 Method Not Allowed")
            return
        }
        guard rawTarget.hasPrefix(expectedPrefix), rawTarget.hasSuffix(".mp4") else {
            sendSimple(connection, status: "403 Forbidden")
            return
        }

        let itemIdEncoded = String(rawTarget.dropFirst(expectedPrefix.count).dropLast(4))
        let itemId = itemIdEncoded.removingPercentEncoding ?? itemIdEncoded

        guard let targetURL = registry.url(for: itemId) else {
            sendSimple(connection, status: "404 Not Found")
            return
        }

        let reader: VaultFileReader
        do {
            reader = try VaultFileReader(fileURL: targetURL, key: key)
        } catch {
            sendSimple(connection, status: "500 Internal Server Error")
            return
        }

        let totalSize = reader.plaintextSize
        var rangeHeader: String?
        for line in lines.dropFirst() {
            if line.lowercased().hasPrefix("range:") {
                rangeHeader = line.dropFirst(6).trimmingCharacters(in: .whitespaces)
                break
            }
        }

        let start: UInt64
        let endInclusive: UInt64
        let isPartial: Bool

        if let rangeHeader, totalSize > 0, let parsed = Self.parseRange(rangeHeader, totalSize: totalSize) {
            start = parsed.lowerBound
            endInclusive = parsed.upperBound
            isPartial = true
        } else if rangeHeader != nil && totalSize > 0 {
            let hdr = "HTTP/1.1 416 Range Not Satisfiable\r\nContent-Range: bytes */\(totalSize)\r\nConnection: close\r\n\r\n"
            connection.send(content: Data(hdr.utf8), completion: .contentProcessed { _ in connection.cancel() })
            return
        } else {
            start = 0
            endInclusive = totalSize > 0 ? totalSize - 1 : 0
            isPartial = false
        }

        let contentLength = totalSize == 0 ? 0 : (endInclusive - start + 1)
        var header = isPartial ? "HTTP/1.1 206 Partial Content\r\n" : "HTTP/1.1 200 OK\r\n"
        header += "Content-Type: video/mp4\r\n"
        header += "Accept-Ranges: bytes\r\n"
        header += "Content-Length: \(contentLength)\r\n"
        if isPartial {
            header += "Content-Range: bytes \(start)-\(endInclusive)/\(totalSize)\r\n"
        }
        header += "Cache-Control: no-store\r\n"
        header += "Connection: close\r\n\r\n"

        connection.send(content: Data(header.utf8), completion: .contentProcessed { [weak self] err in
            if err != nil || method == "HEAD" || contentLength == 0 {
                connection.cancel()
                return
            }
            self?.streamDecryptedRange(
                connection: connection,
                reader: reader,
                currentOffset: start,
                endExclusive: endInclusive + 1
            )
        })
    }

    private nonisolated func streamDecryptedRange(
        connection: NWConnection,
        reader: VaultFileReader,
        currentOffset: UInt64,
        endExclusive: UInt64
    ) {
        guard currentOffset < endExclusive else {
            connection.cancel()
            return
        }
        let maxStep: UInt64 = 512 * 1024 // 512 KiB streaming windows for responsive seeking
        let nextEnd = min(endExclusive, currentOffset + maxStep)
        do {
            let chunk = try reader.readPlaintext(range: currentOffset..<nextEnd)
            connection.send(content: chunk, completion: .contentProcessed { [weak self] err in
                if err != nil {
                    connection.cancel()
                    return
                }
                self?.streamDecryptedRange(
                    connection: connection,
                    reader: reader,
                    currentOffset: nextEnd,
                    endExclusive: endExclusive
                )
            })
        } catch {
            connection.cancel()
        }
    }

    private nonisolated func sendSimple(_ connection: NWConnection, status: String) {
        let resp = "HTTP/1.1 \(status)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(resp.utf8), completion: .contentProcessed { _ in connection.cancel() })
    }

    private nonisolated static func parseRange(_ header: String, totalSize: UInt64) -> ClosedRange<UInt64>? {
        guard header.lowercased().hasPrefix("bytes="), totalSize > 0 else { return nil }
        let spec = String(header.dropFirst(6)).components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces) ?? ""
        let parts = spec.components(separatedBy: "-")
        guard parts.count == 2 else { return nil }
        let rawStart = parts[0].trimmingCharacters(in: .whitespaces)
        let rawEnd = parts[1].trimmingCharacters(in: .whitespaces)

        if rawStart.isEmpty, let suffix = UInt64(rawEnd), suffix > 0 {
            let len = min(suffix, totalSize)
            return (totalSize - len)...(totalSize - 1)
        }
        guard let start = UInt64(rawStart), start < totalSize else { return nil }
        let end: UInt64
        if rawEnd.isEmpty {
            end = totalSize - 1
        } else if let parsedEnd = UInt64(rawEnd) {
            end = min(parsedEnd, totalSize - 1)
        } else {
            return nil
        }
        guard start <= end else { return nil }
        return start...end
    }

    // MARK: - Persistence

    private func loadManifest() {
        guard let data = try? Data(contentsOf: manifestURL),
              let decoded = try? JSONDecoder().decode([OfflineMediaItem].self, from: data) else {
            items = []
            return
        }
        let fm = FileManager.default
        items = decoded.filter { fm.fileExists(atPath: fileURL(for: $0.encryptedVideoFilename).path) }
    }

    private func persistManifest() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: manifestURL, options: .atomic)
        }
    }

    private func syncRegistry() {
        var map: [String: URL] = [:]
        for item in items {
            map[item.id] = fileURL(for: item.encryptedVideoFilename)
        }
        pathRegistry.replaceAll(with: map)
    }

    private func recomputeTotalBytes() {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(at: mediaDirectory, includingPropertiesForKeys: [.fileSizeKey]) else {
            totalBytesUsed = 0
            return
        }
        var sum: Int64 = 0
        for url in contents {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            sum += Int64(size)
        }
        totalBytesUsed = sum
    }
}

private final class VaultPathRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var map: [String: URL] = [:]

    func url(for id: String) -> URL? {
        lock.lock()
        defer { lock.unlock() }
        return map[id]
    }

    func replaceAll(with newMap: [String: URL]) {
        lock.lock()
        defer { lock.unlock() }
        map = newMap
    }
}

private final class OnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func tryClaim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if claimed { return false }
        claimed = true
        return true
    }
}
