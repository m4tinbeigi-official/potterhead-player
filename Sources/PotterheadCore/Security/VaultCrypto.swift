import CryptoKit
import Foundation

public enum VaultCryptoError: LocalizedError {
    case invalidHeader
    case unsupportedVersion(UInt8)
    case corruptedChunk(UInt32)
    case ioError(String)
    case keyGenerationFailed

    public var errorDescription: String? {
        switch self {
        case .invalidHeader: return "ساختار فایل رمزگذاری‌شده نامعتبر است."
        case .unsupportedVersion(let v): return "نسخه رمزگذاری پشتیبانی نمی‌شود (\(v))."
        case .corruptedChunk(let idx): return "بخش \(idx) فایل آفلاین آسیب دیده یا دستکاری شده است."
        case .ioError(let msg): return "خطای خواندن یا نوشتن فایل امن: \(msg)"
        case .keyGenerationFailed: return "ساخت کلید رمزگذاری محلی ناموفق بود."
        }
    }
}

/// Authenticated random-access chunked AES-256-GCM format (`PHV1`).
///
/// Header (32 bytes fixed):
/// - [0..<4]   Magic `"PHV1"`
/// - [4]       Version (`1`)
/// - [5..<8]   Reserved (`0`)
/// - [8..<12]  Chunk plaintext size (UInt32 BE, default 1 MiB)
/// - [12..<20] Total plaintext size (UInt64 BE)
/// - [20..<28] Random per-file nonce prefix (8 bytes)
/// - [28..<32] Reserved (`0`)
///
/// Chunk `i`:
/// - Nonce (12 bytes): `noncePrefix (8 bytes) || UInt32 BE(i)`
/// - AAD: `"PHV1" || version || plaintextSize BE || chunkIndex BE`
/// - Stored bytes: `ciphertext (len <= chunkSize) || GCM tag (16 bytes)`
public struct VaultHeader: Sendable, Equatable {
    public static let magic = Data("PHV1".utf8)
    public static let version: UInt8 = 1
    public static let byteCount = 32
    public static let gcmTagLength = 16
    public static let defaultChunkSize: UInt32 = 1_048_576 // 1 MiB

    public let chunkSize: UInt32
    public let plaintextSize: UInt64
    public let noncePrefix: Data

    public init(chunkSize: UInt32 = defaultChunkSize, plaintextSize: UInt64, noncePrefix: Data) {
        self.chunkSize = chunkSize
        self.plaintextSize = plaintextSize
        self.noncePrefix = noncePrefix
    }

    public func encode() -> Data {
        var data = Data(capacity: Self.byteCount)
        data.append(Self.magic)
        data.append(Self.version)
        data.append(contentsOf: [0, 0, 0])
        data.appendBigEndian(chunkSize)
        data.appendBigEndian(plaintextSize)
        var prefix = noncePrefix.prefix(8)
        while prefix.count < 8 { prefix.append(0) }
        data.append(prefix)
        data.append(contentsOf: [0, 0, 0, 0])
        return data
    }

    public static func decode(from data: Data) throws -> VaultHeader {
        guard data.count >= byteCount else { throw VaultCryptoError.invalidHeader }
        let bytes = [UInt8](data.prefix(byteCount))
        guard Data(bytes[0..<4]) == magic else { throw VaultCryptoError.invalidHeader }
        let ver = bytes[4]
        guard ver == version else { throw VaultCryptoError.unsupportedVersion(ver) }
        let chunkSize = readUInt32BE(bytes, at: 8)
        guard chunkSize > 0 else { throw VaultCryptoError.invalidHeader }
        let totalSize = readUInt64BE(bytes, at: 12)
        let prefix = Data(bytes[20..<28])
        return VaultHeader(chunkSize: chunkSize, plaintextSize: totalSize, noncePrefix: prefix)
    }

    public func nonce(forChunk index: UInt32) throws -> AES.GCM.Nonce {
        var raw = Data(capacity: 12)
        raw.append(noncePrefix.prefix(8))
        raw.appendBigEndian(index)
        return try AES.GCM.Nonce(data: raw)
    }

    public func aad(forChunk index: UInt32) -> Data {
        var d = Data(capacity: 17)
        d.append(Self.magic)
        d.append(Self.version)
        d.appendBigEndian(plaintextSize)
        d.appendBigEndian(index)
        return d
    }

    public var chunkCount: Int {
        guard plaintextSize > 0 else { return 0 }
        let c = UInt64(chunkSize)
        return Int((plaintextSize + c - 1) / c)
    }

    public func encryptedOffset(forChunk index: Int) -> UInt64 {
        UInt64(Self.byteCount) + UInt64(index) * (UInt64(chunkSize) + UInt64(Self.gcmTagLength))
    }

    public func plaintextLength(forChunk index: Int) -> Int {
        let start = UInt64(index) * UInt64(chunkSize)
        guard start < plaintextSize else { return 0 }
        return Int(min(UInt64(chunkSize), plaintextSize - start))
    }
}

public enum VaultCrypto {
    public static func loadOrCreateMasterKey(store: SecureStore, account: String = AppConfig.vaultMasterKeyAccount) throws -> SymmetricKey {
        if let existing = store.load(account: account), existing.count == 32 {
            return SymmetricKey(data: existing)
        }
        let key = SymmetricKey(size: .bits256)
        let raw = key.withUnsafeBytes { Data($0) }
        try store.save(data: raw, account: account)
        return key
    }

    public static func randomNoncePrefix() -> Data {
        var bytes = [UInt8](repeating: 0, count: 8)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status == errSecSuccess {
            return Data(bytes)
        }
        var rng = SystemRandomNumberGenerator()
        for i in bytes.indices {
            bytes[i] = UInt8.random(in: 0...255, using: &rng)
        }
        return Data(bytes)
    }

    public static func sealChunk(
        plaintext: Data,
        index: UInt32,
        header: VaultHeader,
        key: SymmetricKey
    ) throws -> Data {
        let nonce = try header.nonce(forChunk: index)
        let aad = header.aad(forChunk: index)
        let sealed = try AES.GCM.seal(plaintext, using: key, nonce: nonce, authenticating: aad)
        var out = Data(capacity: sealed.ciphertext.count + sealed.tag.count)
        out.append(sealed.ciphertext)
        out.append(sealed.tag)
        return out
    }

    public static func openChunk(
        ciphertextAndTag: Data,
        index: UInt32,
        header: VaultHeader,
        key: SymmetricKey
    ) throws -> Data {
        guard ciphertextAndTag.count >= VaultHeader.gcmTagLength else {
            throw VaultCryptoError.corruptedChunk(index)
        }
        let split = ciphertextAndTag.count - VaultHeader.gcmTagLength
        let ciphertext = ciphertextAndTag.prefix(split)
        let tag = ciphertextAndTag.suffix(VaultHeader.gcmTagLength)
        let nonce = try header.nonce(forChunk: index)
        let aad = header.aad(forChunk: index)
        do {
            let box = try AES.GCM.SealedBox(nonce: nonce, ciphertext: ciphertext, tag: tag)
            return try AES.GCM.open(box, using: key, authenticating: aad)
        } catch {
            throw VaultCryptoError.corruptedChunk(index)
        }
    }

    /// Encrypts an in-memory Data blob (useful for subtitles, small artwork, and tests).
    public static func encryptData(_ plaintext: Data, key: SymmetricKey, chunkSize: UInt32 = VaultHeader.defaultChunkSize) throws -> Data {
        let header = VaultHeader(chunkSize: chunkSize, plaintextSize: UInt64(plaintext.count), noncePrefix: randomNoncePrefix())
        var out = header.encode()
        let total = plaintext.count
        var offset = 0
        var chunkIndex: UInt32 = 0
        while offset < total {
            let end = min(total, offset + Int(chunkSize))
            let slice = plaintext.subdata(in: offset..<end)
            let sealed = try sealChunk(plaintext: slice, index: chunkIndex, header: header, key: key)
            out.append(sealed)
            offset = end
            chunkIndex += 1
        }
        return out
    }

    /// Decrypts a whole PHV1 blob (useful for subtitles/artwork).
    public static func decryptData(_ encrypted: Data, key: SymmetricKey) throws -> Data {
        let header = try VaultHeader.decode(from: encrypted)
        var out = Data()
        out.reserveCapacity(Int(header.plaintextSize))
        for idx in 0..<header.chunkCount {
            let plainLen = header.plaintextLength(forChunk: idx)
            let encStart = Int(header.encryptedOffset(forChunk: idx))
            let encEnd = encStart + plainLen + VaultHeader.gcmTagLength
            guard encEnd <= encrypted.count else { throw VaultCryptoError.corruptedChunk(UInt32(idx)) }
            let chunk = encrypted.subdata(in: encStart..<encEnd)
            let plain = try openChunk(ciphertextAndTag: chunk, index: UInt32(idx), header: header, key: key)
            out.append(plain)
        }
        return out
    }
}

/// Random-access reader for a PHV1 encrypted file on disk.
public final class VaultFileReader: @unchecked Sendable {
    public let fileURL: URL
    public let header: VaultHeader
    private let key: SymmetricKey

    public var plaintextSize: UInt64 { header.plaintextSize }

    public init(fileURL: URL, key: SymmetricKey) throws {
        self.fileURL = fileURL
        self.key = key
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        guard let hdrData = try handle.read(upToCount: VaultHeader.byteCount),
              hdrData.count == VaultHeader.byteCount else {
            throw VaultCryptoError.invalidHeader
        }
        self.header = try VaultHeader.decode(from: hdrData)
    }

    public func readPlaintext(range: Range<UInt64>) throws -> Data {
        guard !range.isEmpty else { return Data() }
        let clampedStart = min(range.lowerBound, header.plaintextSize)
        let clampedEnd = min(range.upperBound, header.plaintextSize)
        guard clampedStart < clampedEnd else { return Data() }

        let chunkSize = UInt64(header.chunkSize)
        let firstChunk = Int(clampedStart / chunkSize)
        let lastChunk = Int((clampedEnd - 1) / chunkSize)

        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }

        var result = Data()
        result.reserveCapacity(Int(clampedEnd - clampedStart))

        for chunkIdx in firstChunk...lastChunk {
            let encOffset = header.encryptedOffset(forChunk: chunkIdx)
            let plainLen = header.plaintextLength(forChunk: chunkIdx)
            let encLen = plainLen + VaultHeader.gcmTagLength
            try handle.seek(toOffset: encOffset)
            guard let encData = try handle.read(upToCount: encLen), encData.count == encLen else {
                throw VaultCryptoError.corruptedChunk(UInt32(chunkIdx))
            }
            let plainChunk = try VaultCrypto.openChunk(
                ciphertextAndTag: encData,
                index: UInt32(chunkIdx),
                header: header,
                key: key
            )

            let chunkPlainStart = UInt64(chunkIdx) * chunkSize
            let sliceStart = Int(max(clampedStart, chunkPlainStart) - chunkPlainStart)
            let sliceEnd = Int(min(clampedEnd - chunkPlainStart, UInt64(plainChunk.count)))
            if sliceStart < sliceEnd {
                result.append(plainChunk.subdata(in: sliceStart..<sliceEnd))
            }
        }
        return result
    }
}

/// Resumable encrypted streaming writer used by DownloadManager so plaintext video never touches disk.
/// During download we store totalSize = knownExpectedSize (updated/rewritten cleanly on finalize).
public final class VaultFileWriter {
    public let fileURL: URL
    public private(set) var header: VaultHeader
    private let key: SymmetricKey
    private let handle: FileHandle
    public private(set) var committedChunks: Int

    /// Opens a fresh or existing partial encrypted file, preserving all previously committed full chunks.
    public init(
        fileURL: URL,
        key: SymmetricKey,
        expectedPlaintextSize: UInt64,
        chunkSize: UInt32 = VaultHeader.defaultChunkSize
    ) throws {
        self.fileURL = fileURL
        self.key = key
        let fm = FileManager.default
        if fm.fileExists(atPath: fileURL.path),
           let existingHandle = try? FileHandle(forUpdating: fileURL),
           let hdrData = try? existingHandle.read(upToCount: VaultHeader.byteCount),
           hdrData.count == VaultHeader.byteCount,
           let parsed = try? VaultHeader.decode(from: hdrData),
           parsed.chunkSize == chunkSize,
           (expectedPlaintextSize == 0 || parsed.plaintextSize == expectedPlaintextSize) {
            self.header = parsed
            self.handle = existingHandle
            let fileLen = (try? fm.attributesOfItem(atPath: fileURL.path)[.size] as? UInt64) ?? UInt64(VaultHeader.byteCount)
            let encChunkStride = UInt64(chunkSize) + UInt64(VaultHeader.gcmTagLength)
            let bodyBytes = fileLen >= UInt64(VaultHeader.byteCount) ? fileLen - UInt64(VaultHeader.byteCount) : 0
            self.committedChunks = Int(bodyBytes / encChunkStride)
            let validTruncate = UInt64(VaultHeader.byteCount) + UInt64(self.committedChunks) * encChunkStride
            try self.handle.truncate(atOffset: validTruncate)
            try self.handle.seekToEnd()
        } else {
            let parent = fileURL.deletingLastPathComponent()
            try fm.createDirectory(at: parent, withIntermediateDirectories: true)
            let freshHeader = VaultHeader(
                chunkSize: chunkSize,
                plaintextSize: expectedPlaintextSize,
                noncePrefix: VaultCrypto.randomNoncePrefix()
            )
            fm.createFile(atPath: fileURL.path, contents: freshHeader.encode())
            self.header = freshHeader
            self.handle = try FileHandle(forUpdating: fileURL)
            try self.handle.seekToEnd()
            self.committedChunks = 0
        }
    }

    public var committedPlaintextBytes: UInt64 {
        UInt64(committedChunks) * UInt64(header.chunkSize)
    }

    public func writeChunk(_ plaintext: Data) throws {
        guard !plaintext.isEmpty else { return }
        let idx = UInt32(committedChunks)
        let sealed = try VaultCrypto.sealChunk(plaintext: plaintext, index: idx, header: header, key: key)
        try handle.seek(toOffset: header.encryptedOffset(forChunk: committedChunks))
        try handle.write(contentsOf: sealed)
        committedChunks += 1
    }

    public func finalize(actualPlaintextSize: UInt64) throws {
        guard actualPlaintextSize == header.plaintextSize else {
            throw VaultCryptoError.ioError("حجم فایل دریافتی با حجم اعلام‌شده توسط سرور هم‌خوانی ندارد.")
        }
        try handle.synchronize()
        try handle.close()
    }

    public func close() {
        try? handle.synchronize()
        try? handle.close()
    }
}

private extension Data {
    mutating func appendBigEndian(_ value: UInt32) {
        var be = value.bigEndian
        Swift.withUnsafeBytes(of: &be) { append(contentsOf: $0) }
    }

    mutating func appendBigEndian(_ value: UInt64) {
        var be = value.bigEndian
        Swift.withUnsafeBytes(of: &be) { append(contentsOf: $0) }
    }
}

private func readUInt32BE(_ bytes: [UInt8], at offset: Int) -> UInt32 {
    (UInt32(bytes[offset]) << 24)
        | (UInt32(bytes[offset + 1]) << 16)
        | (UInt32(bytes[offset + 2]) << 8)
        | UInt32(bytes[offset + 3])
}

private func readUInt64BE(_ bytes: [UInt8], at offset: Int) -> UInt64 {
    var result: UInt64 = 0
    for i in 0..<8 {
        result = (result << 8) | UInt64(bytes[offset + i])
    }
    return result
}
