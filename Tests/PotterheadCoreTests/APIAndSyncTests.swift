import Foundation
import Testing
@testable import PotterheadCore

final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        do {
            let (resp, data) = try handler(request)
            client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

@Suite("API Client, Auth & Progress Sync", .serialized)
struct APIAndSyncTests {
    private func makeStubSession() -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: cfg)
    }

    @Test @MainActor func otpAuthFlowAndKeychainPersistence() async throws {
        let store = InMemorySecureStore()
        let suiteName = "ph-auth-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        StubURLProtocol.handler = { req in
            let url = req.url!
            if url.path == "/api/auth/request-otp" {
                let json = #"{"success":true,"phoneNumber":"09123456789","validityMinutes":5,"message":"کد ارسال شد"}"#
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(json.utf8))
            }
            if url.path == "/api/auth/verify-otp" {
                let json = #"{"success":true,"token":"jwt-abc-123","user":{"id":"u1","phoneNumber":"09123456789","displayName":"هرمیون","house":"gryffindor","smsNotifyEpisodes":true,"authSource":"tv_otp"}}"#
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(json.utf8))
            }
            if url.path == "/api/me" {
                #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer jwt-abc-123")
                let json = #"{"success":true,"user":{"id":"u1","phoneNumber":"09123456789","displayName":"هرمیون","house":"gryffindor","smsNotifyEpisodes":true}}"#
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(json.utf8))
            }
            throw URLError(.unsupportedURL)
        }

        let api = TVAPIClient(baseURL: URL(string: "http://127.0.0.1:5055")!, session: makeStubSession())
        let auth = AuthStore(api: api, secureStore: store, defaults: defaults)

        await auth.requestOTP(rawPhone: "۰۹۱۲۳۴۵۶۷۸۹")
        #expect(auth.otpStep == .enterCode)
        #expect(auth.pendingPhone == "09123456789")

        let loggedIn = await auth.verifyOTP(rawCode: "۱۲۳۴۵۶")
        #expect(loggedIn?.house == .gryffindor)
        #expect(store.loadString(account: AppConfig.authTokenAccount) == "jwt-abc-123")
        #expect(auth.isAuthenticated)

        // Offline relaunch -> stays signed in via cached user
        StubURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        let offlineAuth = AuthStore(api: TVAPIClient(baseURL: URL(string: "http://127.0.0.1:5055")!, session: makeStubSession()), secureStore: store, defaults: defaults)
        await offlineAuth.bootstrapSession()
        #expect(offlineAuth.isAuthenticated)
        #expect(offlineAuth.currentUser?.displayName == "هرمیون")

        // 401 -> forces sign-out and clears Keychain token
        StubURLProtocol.handler = { req in
            let json = #"{"success":false,"message":"expired"}"#
            return (HTTPURLResponse(url: req.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!, Data(json.utf8))
        }
        await offlineAuth.bootstrapSession()
        #expect(!offlineAuth.isAuthenticated)
        #expect(store.loadString(account: AppConfig.authTokenAccount) == nil)
    }

    @Test func watchDecodingAndProgressQueueFlush() async throws {
        let counter = PostCounter()
        StubURLProtocol.handler = { req in
            let url = req.url!
            if url.path == "/api/episodes/hp-s01e01/watch" {
                let json = """
                {
                  "success": true,
                  "title": {"_id": "t1", "slug": "hp", "type": "series", "titleFa": "سریال هری پاتر"},
                  "episode": {"_id": "e1", "slug": "hp-s01e01", "seasonNumber": 1, "episodeNumber": 1, "titleFa": "پسری که زنده ماند", "runtimeSec": 3600, "markers": {"introStart": 10, "introEnd": 90}},
                  "stream": {"assetId": "a1", "compatUrl": "/hls/a1/master.m3u8?md5=x&expires=9999999999", "hevcHdrUrl": "", "spriteVttUrl": "/hls/a1/sprites.vtt", "spriteImageUrl": "/hls/a1/sprites.jpg"},
                  "downloads": [{"id": "d1", "labelFa": "1080p", "quality": "1080p", "sizeBytes": 123456, "downloadUrl": "/dl/a1.mp4"}],
                  "subtitles": [{"_id": "s1", "lang": "fa", "labelFa": "فارسی", "url": "/subtitles/1.vtt", "isDefault": true}],
                  "xRayEntries": [{"_id": "x1", "startSec": 0, "endSec": 120, "kind": "spell", "titleFa": "لوموس", "bodyFa": "نور چوبدستی", "spoilerLevel": "none"}],
                  "progress": {"positionSec": 42, "durationSec": 3600, "completed": false}
                }
                """
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(json.utf8))
            }
            if url.path == "/api/me/progress" && req.httpMethod == "POST" {
                counter.inc()
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(#"{"success":true}"#.utf8))
            }
            if url.path == "/api/glossary/lookup" {
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(#"{"success":true,"entry":{"word":"hogwarts","found":true,"fa":"هاگوارتز","note":"مدرسه"}}"#.utf8))
            }
            throw URLError(.unsupportedURL)
        }

        let api = TVAPIClient(baseURL: URL(string: "http://127.0.0.1:5055")!, session: makeStubSession())
        api.setToken("tok-1")

        let watch = try await api.fetchEpisodeWatch(slug: "hp-s01e01")
        #expect(watch.title.titleFa == "سریال هری پاتر")
        #expect(watch.episode.codeLabel == "S01E01")
        #expect(watch.progress?.positionSec == 42)
        #expect(watch.xRayEntries?.first?.kindLabelFa == "طلسم و ورد")

        let gloss = try await api.lookupGlossary(word: "hogwarts")
        #expect(gloss.entry.found)
        #expect(gloss.entry.fa == "هاگوارتز")

        let queueURL = FileManager.default.temporaryDirectory.appendingPathComponent("pq-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: queueURL) }
        let queue = ProgressSyncQueue(api: api, storageURL: queueURL)
        await queue.record(episodeId: "e1", episodeSlug: "hp-s01e01", positionSec: 185, durationSec: 3600)
        #expect(await queue.pendingCount() == 1)

        let synced = await queue.flush()
        #expect(synced == 1)
        #expect(await queue.pendingCount() == 0)
        #expect(counter.value == 1)
    }

    @Test @MainActor func downloadEncryptsSubtitlesArtworkAndRefreshesExpiredLink() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("ph-dl-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let videoBytes = Data((0..<120_000).map { UInt8(($0 * 13 + 7) % 256) })
        let subBytes = Data("WEBVTT\n\n00:00:01.000 --> 00:00:04.000\nسلام هاگوارتز\n".utf8)
        let artBytes = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])

        let refreshed = FlagBox()
        StubURLProtocol.handler = { req in
            let url = req.url!
            if url.path == "/dl/expired.mp4" {
                return (HTTPURLResponse(url: url, statusCode: 410, httpVersion: nil, headerFields: nil)!, Data())
            }
            if url.path == "/api/episodes/ep1/downloads/dl1/link" {
                refreshed.set()
                let json = #"{"success":true,"downloadUrl":"/dl/fresh.mp4","expiresAt":4102444800}"#
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(json.utf8))
            }
            if url.path == "/dl/fresh.mp4" {
                let hdrs = ["Content-Length": "\(videoBytes.count)", "Accept-Ranges": "bytes"]
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: hdrs)!, videoBytes)
            }
            if url.path == "/subtitles/fa.vtt" {
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, subBytes)
            }
            if url.path == "/media-images/still.jpg" {
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, artBytes)
            }
            throw URLError(.unsupportedURL)
        }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: cfg)

        let api = TVAPIClient(baseURL: URL(string: "http://127.0.0.1:5055")!, session: session)
        let vault = try OfflineVault(rootDirectory: tempDir.appendingPathComponent("vault"), secureStore: InMemorySecureStore())
        let manager = DownloadManager(api: api, vault: vault, urlSession: session)

        let title = try JSONDecoder().decode(TitleItem.self, from: Data(#"{"_id":"t1","slug":"hp","type":"series","titleFa":"سریال هری پاتر","backdropLocal":"/media-images/still.jpg"}"#.utf8))
        let ep = try JSONDecoder().decode(EpisodeItem.self, from: Data(#"{"_id":"ep1","slug":"hp-ep1","seasonNumber":1,"episodeNumber":1,"titleFa":"قسمت اول","runtimeSec":16,"stillLocal":"/media-images/still.jpg"}"#.utf8))
        let opt = DownloadOption(
            id: "dl1", labelFa: "720p MP4", quality: "720p", codec: "H.264", dynamicRange: "SDR",
            audioLabelFa: "انگلیسی", sizeBytes: Int64(videoBytes.count), container: "mp4",
            downloadUrl: "/dl/expired.mp4", expiresAt: 100
        )
        let sub = try JSONDecoder().decode(SubtitleItem.self, from: Data(#"{"_id":"s1","lang":"fa","labelFa":"فارسی","url":"/subtitles/fa.vtt","isDefault":true}"#.utf8))

        manager.enqueue(title: title, episode: ep, option: opt, subtitles: [sub])

        let deadline = Date().addingTimeInterval(5)
        while vault.items.isEmpty && Date() < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }

        #expect(refreshed.isSet)
        let saved = try #require(vault.item(forEpisodeId: "ep1"))
        #expect(saved.sizeBytes == Int64(videoBytes.count))
        #expect(saved.subtitles.count == 1)
        #expect(vault.loadSubtitleText(saved.subtitles[0]) == String(data: subBytes, encoding: .utf8))
        #expect(vault.loadArtworkData(saved) == artBytes)

        let rawOnDisk = try Data(contentsOf: vault.fileURL(for: saved.encryptedVideoFilename))
        #expect(rawOnDisk != videoBytes)
        let reader = try VaultFileReader(fileURL: vault.fileURL(for: saved.encryptedVideoFilename), key: vault.key)
        #expect(try reader.readPlaintext(range: 0..<UInt64(videoBytes.count)) == videoBytes)

        let videoPath = vault.fileURL(for: saved.encryptedVideoFilename).path
        vault.deleteItem(saved)
        #expect(vault.items.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: videoPath))
    }
}

private final class PostCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var _val = 0
    var value: Int { lock.lock(); defer { lock.unlock() }; return _val }
    func inc() { lock.lock(); defer { lock.unlock() }; _val += 1 }
}

private final class FlagBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _set = false
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return _set }
    func set() { lock.lock(); defer { lock.unlock() }; _set = true }
}
