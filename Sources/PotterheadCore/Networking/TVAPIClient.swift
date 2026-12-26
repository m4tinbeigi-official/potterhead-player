import Foundation

public enum TVAPIError: LocalizedError, Sendable, Equatable {
    case invalidURL
    case unauthorized(String)
    case serverError(statusCode: Int, message: String, retryAfterSec: Int? = nil)
    case decodingFailed(String)
    case networkUnavailable(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "آدرس سرور نامعتبر است."
        case .unauthorized(let msg):
            return msg
        case .serverError(_, let msg, _):
            return msg
        case .decodingFailed(let detail):
            return "خطا در خواندن پاسخ سرور: \(detail)"
        case .networkUnavailable(let msg):
            return msg
        }
    }

    public var isUnauthorized: Bool {
        if case .unauthorized = self { return true }
        return false
    }
}

public final class TVAPIClient: @unchecked Sendable {
    private let session: URLSession
    private let lock = NSLock()
    private var _baseURL: URL
    private var _token: String?
    public var onUnauthorized: (@Sendable () -> Void)?

    public init(baseURL: URL = AppConfig.currentBaseURL(), session: URLSession = .shared) {
        self._baseURL = baseURL
        self.session = session
    }

    public var baseURL: URL {
        lock.lock()
        defer { lock.unlock() }
        return _baseURL
    }

    public func setBaseURL(_ url: URL) {
        lock.lock()
        defer { lock.unlock() }
        _baseURL = url
    }

    public var token: String? {
        lock.lock()
        defer { lock.unlock() }
        return _token
    }

    public func setToken(_ newToken: String?) {
        lock.lock()
        defer { lock.unlock() }
        _token = newToken?.isEmpty == false ? newToken : nil
    }

    public func resolveURL(_ rawPath: String?) -> URL? {
        AppConfig.resolveMediaURL(rawPath, baseURL: baseURL)
    }

    // MARK: - Core Request

    public func request<T: Decodable>(
        _ path: String,
        method: String = "GET",
        query: [URLQueryItem] = [],
        body: Encodable? = nil,
        requiresAuth: Bool = false
    ) async throws -> T {
        let currentBase = baseURL
        let cleanPath = path.hasPrefix("/") ? path : "/\(path)"
        guard var components = URLComponents(string: currentBase.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/api" + cleanPath) else {
            throw TVAPIError.invalidURL
        }
        if !query.isEmpty {
            components.queryItems = query
        }
        guard let url = components.url else {
            throw TVAPIError.invalidURL
        }

        var req = URLRequest(url: url, timeoutInterval: 20)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("PotterheadPlayer-macOS/1.0", forHTTPHeaderField: "User-Agent")

        if let currentToken = token {
            req.setValue("Bearer \(currentToken)", forHTTPHeaderField: "Authorization")
        } else if requiresAuth {
            throw TVAPIError.unauthorized("برای دسترسی به این بخش باید وارد حساب خود شوید.")
        }

        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONEncoder().encode(AnyEncodable(body))
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch let err as URLError {
            let msg: String
            switch err.code {
            case .notConnectedToInternet, .networkConnectionLost:
                msg = "اتصال اینترنت برقرار نیست. فایل‌های دانلودشده همچنان در بخش دانلودها قابل تماشا هستند."
            case .timedOut:
                msg = "پاسخ سرور بیش از حد طول کشید. لطفاً دوباره تلاش کنید."
            case .cannotFindHost, .cannotConnectToHost:
                msg = "ارتباط با سرور \(currentBase.host ?? "tv.potterhead.ir") برقرار نشد."
            default:
                msg = "خطای شبکه: \(err.localizedDescription)"
            }
            throw TVAPIError.networkUnavailable(msg)
        }

        guard let http = response as? HTTPURLResponse else {
            throw TVAPIError.networkUnavailable("پاسخ نامعتبر از سرور دریافت شد.")
        }

        if http.statusCode == 401 {
            let parsed = try? JSONDecoder().decode(APIErrorResponse.self, from: data)
            let msg = parsed?.message ?? "نشست شما منقضی شده است. لطفاً دوباره با پیامک وارد شوید."
            if requiresAuth {
                onUnauthorized?()
            }
            throw TVAPIError.unauthorized(msg)
        }

        if !(200...299).contains(http.statusCode) {
            let parsed = try? JSONDecoder().decode(APIErrorResponse.self, from: data)
            let msg = parsed?.message ?? "خطای سرور (کد \(http.statusCode))"
            throw TVAPIError.serverError(statusCode: http.statusCode, message: msg, retryAfterSec: parsed?.retryAfterSec)
        }

        if let envelope = try? JSONDecoder().decode(APIErrorResponse.self, from: data), envelope.success == false {
            throw TVAPIError.serverError(
                statusCode: http.statusCode,
                message: envelope.message ?? "درخواست ناموفق بود.",
                retryAfterSec: envelope.retryAfterSec
            )
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw TVAPIError.decodingFailed(error.localizedDescription)
        }
    }

    public func fetchRawData(from url: URL) async throws -> Data {
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("PotterheadPlayer-macOS/1.0", forHTTPHeaderField: "User-Agent")
        if let t = token {
            req.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw TVAPIError.networkUnavailable("دریافت فایل ناموفق بود.")
        }
        return data
    }

    // MARK: - Auth Endpoints

    public func requestOTP(phoneNumber: String) async throws -> OTPRequestResponse {
        struct Payload: Encodable { let phoneNumber: String }
        return try await request("/auth/request-otp", method: "POST", body: Payload(phoneNumber: phoneNumber))
    }

    public func verifyOTP(phoneNumber: String, code: String, displayName: String? = nil) async throws -> AuthVerifyResponse {
        struct Payload: Encodable { let phoneNumber: String; let code: String; let displayName: String? }
        return try await request("/auth/verify-otp", method: "POST", body: Payload(phoneNumber: phoneNumber, code: code, displayName: displayName))
    }

    public func fetchMe() async throws -> UserResponse {
        try await request("/me", requiresAuth: true)
    }

    public func updateProfile(displayName: String? = nil, house: HouseKey? = nil, smsNotifyEpisodes: Bool? = nil) async throws -> UserResponse {
        struct Payload: Encodable {
            let displayName: String?
            let house: String?
            let smsNotifyEpisodes: Bool?
        }
        return try await request(
            "/me",
            method: "PUT",
            body: Payload(displayName: displayName, house: house?.rawValue, smsNotifyEpisodes: smsNotifyEpisodes),
            requiresAuth: true
        )
    }

    public func checkHealth() async throws -> BasicResponse {
        try await request("/health")
    }

    // MARK: - Catalog Endpoints

    public func fetchHome() async throws -> HomeResponse {
        try await request("/home")
    }

    public func fetchTitles(type: TitleType? = nil, query: String? = nil) async throws -> TitlesListResponse {
        var items: [URLQueryItem] = []
        if let type { items.append(URLQueryItem(name: "type", value: type.rawValue)) }
        if let query, !query.isEmpty { items.append(URLQueryItem(name: "q", value: query)) }
        return try await request("/titles", query: items)
    }

    public func fetchTitleDetail(slug: String) async throws -> TitleDetailResponse {
        let escaped = slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? slug
        return try await request("/titles/\(escaped)")
    }

    public func fetchPersonDetail(slug: String) async throws -> PersonDetailResponse {
        let escaped = slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? slug
        return try await request("/people/\(escaped)")
    }

    public func fetchCharacterDetail(slug: String) async throws -> CharacterDetailResponse {
        let escaped = slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? slug
        return try await request("/characters/\(escaped)")
    }

    public func search(query: String) async throws -> SearchResponse {
        try await request("/search", query: [URLQueryItem(name: "q", value: query)])
    }

    // MARK: - Playback & Glossary

    public func fetchEpisodeWatch(slug: String) async throws -> WatchResponse {
        let escaped = slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? slug
        return try await request("/episodes/\(escaped)/watch")
    }

    public func refreshDownloadLink(episodeId: String, downloadId: String) async throws -> RefreshDownloadLinkResponse {
        let ep = episodeId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? episodeId
        let dl = downloadId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? downloadId
        return try await request("/episodes/\(ep)/downloads/\(dl)/link")
    }

    public func lookupGlossary(word: String) async throws -> GlossaryResponse {
        try await request("/glossary/lookup", query: [URLQueryItem(name: "word", value: word)])
    }

    // MARK: - Sync: Progress & Watchlist

    public func fetchMyProgress() async throws -> ProgressListResponse {
        try await request("/me/progress", requiresAuth: true)
    }

    @discardableResult
    public func saveProgress(episodeId: String, positionSec: Double, durationSec: Double) async throws -> BasicResponse {
        struct Payload: Encodable {
            let episodeId: String
            let positionSec: Double
            let durationSec: Double
        }
        return try await request(
            "/me/progress",
            method: "POST",
            body: Payload(episodeId: episodeId, positionSec: positionSec, durationSec: durationSec),
            requiresAuth: true
        )
    }

    public func fetchMyWatchlist() async throws -> WatchlistResponse {
        try await request("/me/watchlist", requiresAuth: true)
    }

    public func checkWatchlist(titleId: String) async throws -> WatchlistToggleResponse {
        try await request("/me/watchlist/check/\(titleId)", requiresAuth: true)
    }

    public func toggleWatchlist(titleId: String) async throws -> WatchlistToggleResponse {
        struct Payload: Encodable { let titleId: String }
        return try await request("/me/watchlist/toggle", method: "POST", body: Payload(titleId: titleId), requiresAuth: true)
    }

    // MARK: - Community: Comments & Ratings

    public func fetchComments(episodeId: String, sort: String = "newest") async throws -> CommentsListResponse {
        try await request("/episodes/\(episodeId)/comments", query: [URLQueryItem(name: "sort", value: sort)])
    }

    public func postComment(
        episodeId: String,
        body: String,
        timestampSec: Double? = nil,
        isSpoiler: Bool = false,
        parentId: String? = nil
    ) async throws -> CreateCommentResponse {
        struct Payload: Encodable {
            let body: String
            let timestampSec: Double?
            let isSpoiler: Bool
            let parentId: String?
        }
        return try await request(
            "/episodes/\(episodeId)/comments",
            method: "POST",
            body: Payload(
                body: body,
                timestampSec: timestampSec.map { floor($0) },
                isSpoiler: isSpoiler,
                parentId: parentId
            ),
            requiresAuth: true
        )
    }

    public func likeComment(commentId: String) async throws -> LikeCommentResponse {
        try await request("/comments/\(commentId)/like", method: "POST", requiresAuth: true)
    }

    public func reportComment(commentId: String) async throws -> BasicResponse {
        try await request("/comments/\(commentId)/report", method: "POST", requiresAuth: true)
    }

    public func submitRating(episodeId: String, score: Int, house: HouseKey? = nil) async throws -> SubmitRatingResponse {
        struct Payload: Encodable { let score: Int; let house: String? }
        return try await request(
            "/episodes/\(episodeId)/rating",
            method: "POST",
            body: Payload(score: score, house: house?.rawValue),
            requiresAuth: true
        )
    }
}

private struct AnyEncodable: Encodable {
    private let _encode: (Encoder) throws -> Void
    init(_ value: Encodable) {
        self._encode = value.encode(to:)
    }
    func encode(to encoder: Encoder) throws {
        try _encode(encoder)
    }
}
