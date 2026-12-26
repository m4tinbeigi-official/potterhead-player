import CryptoKit
import Foundation
import Testing
@testable import PotterheadCore

@Suite("Encrypted Offline Vault and Loopback Server")
struct VaultCryptoAndLoopbackTests {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ph-vault-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func blobRoundtripAndTamperRejection() throws {
        let store = InMemorySecureStore()
        let key1 = try VaultCrypto.loadOrCreateMasterKey(store: store)
        let key2 = try VaultCrypto.loadOrCreateMasterKey(store: store)
        #expect(key1.withUnsafeBytes { Data($0) } == key2.withUnsafeBytes { Data($0) })

        let plaintext = Data("Expecto Patronum — Secret Harry Potter Subtitle Track 12345".utf8)
        let encrypted = try VaultCrypto.encryptData(plaintext, key: key1, chunkSize: 16)
        #expect(encrypted != plaintext)
        #expect(encrypted.range(of: Data("Patronum".utf8)) == nil)

        let decrypted = try VaultCrypto.decryptData(encrypted, key: key1)
        #expect(decrypted == plaintext)

        var tampered = encrypted
        tampered[VaultHeader.byteCount + 5] ^= 0xFF
        #expect(throws: (any Error).self) {
            _ = try VaultCrypto.decryptData(tampered, key: key1)
        }
    }

    @Test func chunkedResumeWriterAndRangeReader() throws {
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let chunkSize: UInt32 = 1024
        let original = Data((0..<3500).map { UInt8($0 % 251) })
        let fileURL = tempDir.appendingPathComponent("video.phv")
        let key = SymmetricKey(size: .bits256)

        do {
            let writer = try VaultFileWriter(fileURL: fileURL, key: key, expectedPlaintextSize: UInt64(original.count), chunkSize: chunkSize)
            try writer.writeChunk(original.subdata(in: 0..<1024))
            try writer.writeChunk(original.subdata(in: 1024..<2048))
            #expect(writer.committedChunks == 2)
            writer.close()
        }

        // Inject trailing partial garbage bytes
        let h = try FileHandle(forUpdating: fileURL)
        try h.seekToEnd()
        try h.write(contentsOf: Data(repeating: 0xAA, count: 17))
        try h.close()

        do {
            let writer = try VaultFileWriter(fileURL: fileURL, key: key, expectedPlaintextSize: UInt64(original.count), chunkSize: chunkSize)
            #expect(writer.committedChunks == 2)
            #expect(writer.committedPlaintextBytes == 2048)
            try writer.writeChunk(original.subdata(in: 2048..<3072))
            try writer.writeChunk(original.subdata(in: 3072..<3500))
            try writer.finalize(actualPlaintextSize: UInt64(original.count))
        }

        let reader = try VaultFileReader(fileURL: fileURL, key: key)
        #expect(try reader.readPlaintext(range: 0..<3500) == original)
        #expect(try reader.readPlaintext(range: 900..<2150) == original.subdata(in: 900..<2150))
        #expect(try reader.readPlaintext(range: 3490..<3500) == original.subdata(in: 3490..<3500))
    }

    @Test @MainActor func loopbackServerRangeAndAuth() async throws {
        let tempDir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = InMemorySecureStore()
        let vault = try OfflineVault(rootDirectory: tempDir.appendingPathComponent("vault"), secureStore: store)
        defer { vault.stopLoopbackServer() }

        let plaintext = Data((0..<4096).map { UInt8(($0 * 7) % 256) })
        let encName = "ep-test.phv"
        let encData = try VaultCrypto.encryptData(plaintext, key: vault.key, chunkSize: 1024)
        try encData.write(to: vault.fileURL(for: encName))

        let item = OfflineMediaItem(
            id: "ep1-dl1",
            episodeId: "ep1",
            episodeSlug: "hp-ep1",
            titleId: "t1",
            titleSlug: "hp",
            titleFa: "هری پاتر",
            episodeTitleFa: "قسمت ۱",
            seasonNumber: 1,
            episodeNumber: 1,
            downloadId: "dl1",
            qualityLabelFa: "720p",
            quality: "720p",
            durationSec: 16,
            sizeBytes: Int64(plaintext.count),
            encryptedVideoFilename: encName,
            encryptedArtworkFilename: nil,
            subtitles: [],
            markers: nil,
            lastPositionSec: 0,
            downloadedAt: Date()
        )
        vault.saveItem(item)

        let url = try await vault.playbackURL(for: item)

        var rangeReq = URLRequest(url: url)
        rangeReq.setValue("bytes=1000-2099", forHTTPHeaderField: "Range")
        let (rangeData, rangeResp) = try await URLSession.shared.data(for: rangeReq)
        let http = try #require(rangeResp as? HTTPURLResponse)
        #expect(http.statusCode == 206)
        #expect(http.value(forHTTPHeaderField: "Content-Range") == "bytes 1000-2099/4096")
        #expect(rangeData == plaintext.subdata(in: 1000..<2100))

        let (fullData, fullResp) = try await URLSession.shared.data(from: url)
        #expect((fullResp as? HTTPURLResponse)?.statusCode == 200)
        #expect(fullData == plaintext)

        let badURL = URL(string: "http://127.0.0.1:\(vault.loopbackPort!)/vault/wrong-token/ep1-dl1.mp4")!
        let (_, badResp) = try await URLSession.shared.data(from: badURL)
        #expect((badResp as? HTTPURLResponse)?.statusCode == 403)
    }
}
