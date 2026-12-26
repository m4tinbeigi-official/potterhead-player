import Foundation

// MARK: - Generic Envelope

public struct APIErrorResponse: Codable, Sendable {
    public let success: Bool?
    public let message: String?
    public let retryAfterSec: Int?
    public let attemptsRemaining: Int?
}

public struct BasicResponse: Codable, Sendable {
    public let success: Bool
    public let message: String?
}

// MARK: - Auth & User

public struct OTPRequestResponse: Codable, Sendable {
    public let success: Bool
    public let phoneNumber: String?
    public let expiresAt: String?
    public let validityMinutes: Int?
    public let message: String?
}

public struct AuthVerifyResponse: Codable, Sendable {
    public let success: Bool
    public let token: String
    public let user: TVUser
}

public struct UserResponse: Codable, Sendable {
    public let success: Bool
    public let user: TVUser
    public let message: String?
}

public struct TVUser: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let displayName: String
    public let phoneNumber: String?
    public let house: HouseKey?
    public let avatarUrl: String?
    public let smsNotifyEpisodes: Bool?
    public let authSource: String?

    public init(
        id: String,
        displayName: String,
        phoneNumber: String? = nil,
        house: HouseKey? = nil,
        avatarUrl: String? = nil,
        smsNotifyEpisodes: Bool? = nil,
        authSource: String? = "tv_otp"
    ) {
        self.id = id
        self.displayName = displayName
        self.phoneNumber = phoneNumber
        self.house = house
        self.avatarUrl = avatarUrl
        self.smsNotifyEpisodes = smsNotifyEpisodes
        self.authSource = authSource
    }

    enum CodingKeys: String, CodingKey {
        case id, _id, displayName, phoneNumber, house, avatarUrl, smsNotifyEpisodes, authSource
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? (try? c.decode(String.self, forKey: ._id)) ?? ""
        displayName = (try? c.decode(String.self, forKey: .displayName)) ?? "جادوگر پاترهد"
        phoneNumber = try? c.decodeIfPresent(String.self, forKey: .phoneNumber)
        if let rawHouse = try? c.decodeIfPresent(String.self, forKey: .house) {
            house = HouseKey(rawValue: rawHouse.lowercased())
        } else {
            house = nil
        }
        avatarUrl = try? c.decodeIfPresent(String.self, forKey: .avatarUrl)
        smsNotifyEpisodes = try? c.decodeIfPresent(Bool.self, forKey: .smsNotifyEpisodes)
        authSource = try? c.decodeIfPresent(String.self, forKey: .authSource)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(displayName, forKey: .displayName)
        try c.encodeIfPresent(phoneNumber, forKey: .phoneNumber)
        try c.encodeIfPresent(house?.rawValue, forKey: .house)
        try c.encodeIfPresent(avatarUrl, forKey: .avatarUrl)
        try c.encodeIfPresent(smsNotifyEpisodes, forKey: .smsNotifyEpisodes)
        try c.encodeIfPresent(authSource, forKey: .authSource)
    }
}

// MARK: - Rating Summary

public struct RatingBucket: Codable, Sendable, Equatable {
    public let average: Double
    public let count: Int
}

public struct RatingSummary: Codable, Sendable, Equatable {
    public let average: Double
    public let count: Int
    public let byHouse: [String: RatingBucket]?

    public init(average: Double = 0, count: Int = 0, byHouse: [String: RatingBucket]? = nil) {
        self.average = average
        self.count = count
        self.byHouse = byHouse
    }
}

// MARK: - Catalog

public enum TitleType: String, Codable, Sendable, CaseIterable {
    case series
    case movie
    case documentary
    case trailer
    case bts
    case special

    public var labelFa: String {
        switch self {
        case .series: return "سریال"
        case .movie: return "فیلم سینمایی"
        case .documentary: return "مستند"
        case .trailer: return "تریلر"
        case .bts: return "پشت‌صحنه"
        case .special: return "ویژه‌برنامه"
        }
    }
}

public struct TitleItem: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let slug: String
    public let type: String
    public let titleFa: String
    public let titleEn: String?
    public let taglineFa: String?
    public let synopsisFa: String?
    public let synopsisEn: String?
    public let releaseYear: Int?
    public let endYear: Int?
    public let status: String?
    public let network: String?
    public let country: String?
    public let genresFa: [String]?
    public let runtimeSec: Double?
    public let posterLocal: String?
    public let backdropLocal: String?
    public let bookMappingFa: String?
    public let isFeatured: Bool?
    public let ratingSummary: RatingSummary?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case slug, type, titleFa, titleEn, taglineFa, synopsisFa, synopsisEn
        case releaseYear, endYear, status, network, country, genresFa, runtimeSec
        case posterLocal, backdropLocal, bookMappingFa, isFeatured, ratingSummary
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        slug = (try? c.decode(String.self, forKey: .slug)) ?? ""
        type = (try? c.decode(String.self, forKey: .type)) ?? "series"
        titleFa = (try? c.decode(String.self, forKey: .titleFa)) ?? ""
        titleEn = try? c.decodeIfPresent(String.self, forKey: .titleEn)
        taglineFa = try? c.decodeIfPresent(String.self, forKey: .taglineFa)
        synopsisFa = try? c.decodeIfPresent(String.self, forKey: .synopsisFa)
        synopsisEn = try? c.decodeIfPresent(String.self, forKey: .synopsisEn)
        releaseYear = try? c.decodeIfPresent(Int.self, forKey: .releaseYear)
        endYear = try? c.decodeIfPresent(Int.self, forKey: .endYear)
        status = try? c.decodeIfPresent(String.self, forKey: .status)
        network = try? c.decodeIfPresent(String.self, forKey: .network)
        country = try? c.decodeIfPresent(String.self, forKey: .country)
        genresFa = try? c.decodeIfPresent([String].self, forKey: .genresFa)
        runtimeSec = try? c.decodeIfPresent(Double.self, forKey: .runtimeSec)
        posterLocal = try? c.decodeIfPresent(String.self, forKey: .posterLocal)
        backdropLocal = try? c.decodeIfPresent(String.self, forKey: .backdropLocal)
        bookMappingFa = try? c.decodeIfPresent(String.self, forKey: .bookMappingFa)
        isFeatured = try? c.decodeIfPresent(Bool.self, forKey: .isFeatured)
        ratingSummary = try? c.decodeIfPresent(RatingSummary.self, forKey: .ratingSummary)
    }

    public static func == (lhs: TitleItem, rhs: TitleItem) -> Bool { lhs.id == rhs.id && lhs.slug == rhs.slug }
    public func hash(into hasher: inout Hasher) { hasher.combine(id); hasher.combine(slug) }

    public var titleTypeEnum: TitleType? { TitleType(rawValue: type) }
}

public struct SeasonItem: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let titleId: String?
    public let seasonNumber: Int
    public let nameFa: String
    public let nameEn: String?
    public let overviewFa: String?
    public let bookTitleFa: String?
    public let posterLocal: String?
    public let airDate: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case titleId, seasonNumber, nameFa, nameEn, overviewFa, bookTitleFa, posterLocal, airDate
    }
}

public struct EpisodeMediaBadge: Codable, Sendable, Equatable {
    public let status: String?
    public let isHdr: Bool?
    public let height: Int?
    public let hasDualAudio: Bool?
    public let qualities: [String]?
    public let downloadCount: Int?
}

public struct SkipMarkerAction: Equatable, Sendable {
    public let label: String
    public let targetSec: Double

    public init(label: String, targetSec: Double) {
        self.label = label
        self.targetSec = targetSec
    }
}

public struct EpisodeMarkers: Codable, Sendable, Equatable {
    public let recapStart: Double?
    public let recapEnd: Double?
    public let introStart: Double?
    public let introEnd: Double?
    public let creditsStart: Double?
    public let creditsEnd: Double?

    public init(
        recapStart: Double? = nil,
        recapEnd: Double? = nil,
        introStart: Double? = nil,
        introEnd: Double? = nil,
        creditsStart: Double? = nil,
        creditsEnd: Double? = nil
    ) {
        self.recapStart = recapStart
        self.recapEnd = recapEnd
        self.introStart = introStart
        self.introEnd = introEnd
        self.creditsStart = creditsStart
        self.creditsEnd = creditsEnd
    }

    /// Computes the active skip button (recap, opening intro, or ending credits) for movies and series.
    public func skipAction(at currentTime: Double, duration: Double, hasNextEpisode: Bool) -> SkipMarkerAction? {
        if let rs = recapStart, let re = recapEnd, re > rs, currentTime >= rs, currentTime < re - 1 {
            return SkipMarkerAction(label: "رد کردن خلاصه", targetSec: re)
        }
        if let isStart = introStart, let isEnd = introEnd, isEnd > isStart, currentTime >= isStart, currentTime < isEnd - 1 {
            return SkipMarkerAction(label: "رد کردن تیتراژ", targetSec: isEnd)
        }
        if let cs = creditsStart, let ce = creditsEnd, ce > cs {
            if currentTime >= cs && currentTime < ce - 1 {
                return SkipMarkerAction(label: "رد کردن تیتراژ پایانی", targetSec: ce)
            }
            return nil
        }
        if !hasNextEpisode, let cs = creditsStart, creditsEnd == nil, duration > 0, currentTime >= cs, currentTime < duration - 2 {
            return SkipMarkerAction(label: "رد کردن تیتراژ پایانی", targetSec: max(0, duration - 1))
        }
        return nil
    }
}

public struct EpisodeTitleRef: Codable, Sendable, Equatable {
    public let id: String?
    public let slug: String?
    public let titleFa: String?
    public let titleEn: String?
    public let type: String?
    public let posterLocal: String?
    public let backdropLocal: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case slug, titleFa, titleEn, type, posterLocal, backdropLocal
    }
}

public struct EpisodeItem: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let slug: String
    public let seasonNumber: Int
    public let episodeNumber: Int
    public let titleFa: String
    public let titleEn: String?
    public let synopsisFa: String?
    public let runtimeSec: Double?
    public let stillLocal: String?
    public let airDate: String?
    public let publishStatus: String?
    public let ratingSummary: RatingSummary?
    public let titleRef: EpisodeTitleRef?
    public let hasStream: Bool?
    public let has4kHdr: Bool?
    public let hasDualAudio: Bool?
    public let media: EpisodeMediaBadge?
    public let markers: EpisodeMarkers?
    public let triviaFa: [String]?
    public let viewsCount: Int?
    public let commentsCount: Int?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case slug, seasonNumber, episodeNumber, titleFa, titleEn, synopsisFa
        case runtimeSec, stillLocal, airDate, publishStatus, ratingSummary
        case title, titleId, hasStream, has4kHdr, hasDualAudio, media, markers
        case triviaFa, viewsCount, commentsCount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        slug = (try? c.decode(String.self, forKey: .slug)) ?? ""
        seasonNumber = (try? c.decode(Int.self, forKey: .seasonNumber)) ?? 1
        episodeNumber = (try? c.decode(Int.self, forKey: .episodeNumber)) ?? 1
        titleFa = (try? c.decode(String.self, forKey: .titleFa)) ?? ""
        titleEn = try? c.decodeIfPresent(String.self, forKey: .titleEn)
        synopsisFa = try? c.decodeIfPresent(String.self, forKey: .synopsisFa)
        runtimeSec = try? c.decodeIfPresent(Double.self, forKey: .runtimeSec)
        stillLocal = try? c.decodeIfPresent(String.self, forKey: .stillLocal)
        airDate = try? c.decodeIfPresent(String.self, forKey: .airDate)
        publishStatus = try? c.decodeIfPresent(String.self, forKey: .publishStatus)
        ratingSummary = try? c.decodeIfPresent(RatingSummary.self, forKey: .ratingSummary)
        if let ref = try? c.decodeIfPresent(EpisodeTitleRef.self, forKey: .title) {
            titleRef = ref
        } else if let ref = try? c.decodeIfPresent(EpisodeTitleRef.self, forKey: .titleId) {
            titleRef = ref
        } else {
            titleRef = nil
        }
        hasStream = try? c.decodeIfPresent(Bool.self, forKey: .hasStream)
        has4kHdr = try? c.decodeIfPresent(Bool.self, forKey: .has4kHdr)
        hasDualAudio = try? c.decodeIfPresent(Bool.self, forKey: .hasDualAudio)
        media = try? c.decodeIfPresent(EpisodeMediaBadge.self, forKey: .media)
        markers = try? c.decodeIfPresent(EpisodeMarkers.self, forKey: .markers)
        triviaFa = try? c.decodeIfPresent([String].self, forKey: .triviaFa)
        viewsCount = try? c.decodeIfPresent(Int.self, forKey: .viewsCount)
        commentsCount = try? c.decodeIfPresent(Int.self, forKey: .commentsCount)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(slug, forKey: .slug)
        try c.encode(seasonNumber, forKey: .seasonNumber)
        try c.encode(episodeNumber, forKey: .episodeNumber)
        try c.encode(titleFa, forKey: .titleFa)
        try c.encodeIfPresent(titleEn, forKey: .titleEn)
        try c.encodeIfPresent(synopsisFa, forKey: .synopsisFa)
        try c.encodeIfPresent(runtimeSec, forKey: .runtimeSec)
        try c.encodeIfPresent(stillLocal, forKey: .stillLocal)
        try c.encodeIfPresent(airDate, forKey: .airDate)
        try c.encodeIfPresent(publishStatus, forKey: .publishStatus)
        try c.encodeIfPresent(ratingSummary, forKey: .ratingSummary)
        try c.encodeIfPresent(titleRef, forKey: .title)
        try c.encodeIfPresent(hasStream, forKey: .hasStream)
        try c.encodeIfPresent(has4kHdr, forKey: .has4kHdr)
        try c.encodeIfPresent(hasDualAudio, forKey: .hasDualAudio)
        try c.encodeIfPresent(media, forKey: .media)
        try c.encodeIfPresent(markers, forKey: .markers)
        try c.encodeIfPresent(triviaFa, forKey: .triviaFa)
        try c.encodeIfPresent(viewsCount, forKey: .viewsCount)
        try c.encodeIfPresent(commentsCount, forKey: .commentsCount)
    }

    public var isPlayable: Bool {
        hasStream == true || media?.status == "ready"
    }

    public var isHdrAvailable: Bool {
        has4kHdr == true || media?.isHdr == true
    }

    public var codeLabel: String {
        String(format: "S%02dE%02d", seasonNumber, episodeNumber)
    }
}

public struct HomeResponse: Codable, Sendable {
    public let success: Bool
    public let hero: TitleItem?
    public let featured: [TitleItem]?
    public let series: [TitleItem]
    public let movies: [TitleItem]
    public let extras: [TitleItem]
    public let latestEpisodes: [EpisodeItem]
}

public struct TitlesListResponse: Codable, Sendable {
    public let success: Bool
    public let items: [TitleItem]
}

public struct TitleDetailResponse: Codable, Sendable {
    public let success: Bool
    public let title: TitleItem
    public let seasons: [SeasonItem]
    public let episodes: [EpisodeItem]
    public let cast: [CreditItem]
    public let crew: [CreditItem]
}

// MARK: - People, Characters & Credits

public struct PersonItem: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let slug: String
    public let nameFa: String
    public let nameEn: String?
    public let biographyFa: String?
    public let birthDate: String?
    public let birthPlace: String?
    public let primaryDepartment: String?
    public let profileLocal: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case slug, nameFa, nameEn, biographyFa, birthDate, birthPlace, primaryDepartment, profileLocal
    }
}

public struct CharacterItem: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let slug: String
    public let nameFa: String
    public let nameEn: String?
    public let house: String?
    public let bloodStatusFa: String?
    public let wandFa: String?
    public let patronusFa: String?
    public let speciesFa: String?
    public let birthYear: String?
    public let bioFa: String?
    public let bookVsFilmVsSeriesFa: String?
    public let firstAppearanceFa: String?
    public let avatarLocal: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case slug, nameFa, nameEn, house, bloodStatusFa, wandFa, patronusFa
        case speciesFa, birthYear, bioFa, bookVsFilmVsSeriesFa, firstAppearanceFa, avatarLocal
    }

    public var houseKey: HouseKey? {
        guard let house else { return nil }
        return HouseKey(rawValue: house.lowercased())
    }
}

public struct CreditItem: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let creditType: String?
    public let department: String?
    public let jobFa: String?
    public let jobEn: String?
    public let roleFa: String?
    public let roleEn: String?
    public let order: Int?
    public let personId: PersonItem?
    public let characterId: CharacterItem?
    public let titleId: EpisodeTitleRef?
    public let episodeId: EpisodeSummaryRef?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case creditType, department, jobFa, jobEn, roleFa, roleEn, order
        case personId, characterId, titleId, episodeId
    }
}

public struct EpisodeSummaryRef: Codable, Sendable, Equatable {
    public let id: String?
    public let slug: String?
    public let seasonNumber: Int?
    public let episodeNumber: Int?
    public let titleFa: String?
    public let stillLocal: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case slug, seasonNumber, episodeNumber, titleFa, stillLocal
    }
}

public struct PersonDetailResponse: Codable, Sendable {
    public let success: Bool
    public let person: PersonItem
    public let credits: [CreditItem]
}

public struct CharacterDetailResponse: Codable, Sendable {
    public let success: Bool
    public let character: CharacterItem
    public let portrayals: [CreditItem]
}

public struct SearchResponse: Codable, Sendable {
    public let success: Bool
    public let query: String?
    public let titles: [TitleItem]
    public let episodes: [EpisodeItem]
    public let people: [PersonItem]
    public let characters: [CharacterItem]
}

// MARK: - Playback, Stream, Subtitles, Downloads & X-Ray

public struct ProbeSummary: Codable, Sendable, Equatable {
    public let durationSec: Double?
    public let width: Int?
    public let height: Int?
    public let videoCodec: String?
    public let isHdr: Bool?
}

public struct StreamRendition: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(label)-\(height ?? 0)-\(codec)" }
    public let label: String
    public let width: Int?
    public let height: Int?
    public let codec: String
    public let dynamicRange: String?
    public let bitrateKbps: Int?
}

public struct StreamAudioTrack: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(lang)-\(labelFa)" }
    public let lang: String
    public let labelFa: String
    public let channels: Int?
    public let codec: String?
    public let isDefault: Bool?
}

public struct StreamPayload: Codable, Sendable, Equatable {
    public let assetId: String
    public let compatUrl: String
    public let hevcHdrUrl: String?
    public let expiresAt: Int64?
    public let spriteVttUrl: String?
    public let spriteImageUrl: String?
    public let probeSummary: ProbeSummary?
    public let renditions: [StreamRendition]?
    public let audioTracks: [StreamAudioTrack]?
}

public struct DownloadOption: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let labelFa: String
    public let quality: String
    public let codec: String?
    public let dynamicRange: String?
    public let audioLabelFa: String?
    public let sizeBytes: Int64
    public let container: String?
    public let downloadUrl: String
    public let expiresAt: Int64?
}

public struct RefreshDownloadLinkResponse: Codable, Sendable {
    public let success: Bool
    public let downloadUrl: String
    public let expiresAt: Int64?
}

public struct SubtitleItem: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let lang: String
    public let labelFa: String
    public let format: String?
    public let url: String
    public let offsetMs: Int?
    public let isDefault: Bool?
    public let translatorCredit: String?
    public let hearingImpaired: Bool?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case lang, labelFa, format, url, offsetMs, isDefault, translatorCredit, hearingImpaired
    }
}

public struct XRayEntryItem: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let startSec: Double
    public let endSec: Double
    public let kind: String
    public let titleFa: String
    public let bodyFa: String
    public let spoilerLevel: String?
    public let linkedPersonId: PersonItem?
    public let linkedCharacterId: CharacterItem?
    public let imageLocal: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case startSec, endSec, kind, titleFa, bodyFa, spoilerLevel
        case linkedPersonId, linkedCharacterId, imageLocal
    }

    public var kindLabelFa: String {
        switch kind {
        case "character": return "شخصیت"
        case "location": return "مکان"
        case "spell": return "طلسم و ورد"
        case "creature": return "موجود جادویی"
        case "book_compare": return "مقایسه با کتاب"
        case "music": return "موسیقی"
        default: return "نکته جالب"
        }
    }
}

public struct ProgressSnapshot: Codable, Sendable, Equatable {
    public let positionSec: Double
    public let durationSec: Double
    public let completed: Bool

    public init(positionSec: Double, durationSec: Double, completed: Bool) {
        self.positionSec = positionSec
        self.durationSec = durationSec
        self.completed = completed
    }
}

public struct WatchResponse: Codable, Sendable {
    public let success: Bool
    public let title: TitleItem
    public let episode: EpisodeItem
    public let stream: StreamPayload?
    public let downloads: [DownloadOption]?
    public let subtitles: [SubtitleItem]?
    public let cast: [CreditItem]?
    public let crew: [CreditItem]?
    public let xRayEntries: [XRayEntryItem]?
    public let seasonEpisodes: [EpisodeItem]?
    public let prevEpisode: EpisodeItem?
    public let nextEpisode: EpisodeItem?
    public let progress: ProgressSnapshot?
}

// MARK: - Glossary

public struct GlossaryEntry: Codable, Sendable, Equatable {
    public let word: String
    public let found: Bool
    public let fa: String
    public let note: String?

    public init(word: String, found: Bool, fa: String, note: String? = nil) {
        self.word = word
        self.found = found
        self.fa = fa
        self.note = note
    }
}

public struct GlossaryResponse: Codable, Sendable {
    public let success: Bool
    public let entry: GlossaryEntry
}

// MARK: - Progress & Watchlist

public struct WatchProgressRecord: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let episodeId: EpisodeItem?
    public let titleId: TitleItem?
    public let positionSec: Double
    public let durationSec: Double
    public let completed: Bool
    public let lastWatchedAt: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case episodeId, titleId, positionSec, durationSec, completed, lastWatchedAt
    }

    public var fraction: Double {
        guard durationSec > 0 else { return 0 }
        return min(1, max(0, positionSec / durationSec))
    }
}

public struct ProgressListResponse: Codable, Sendable {
    public let success: Bool
    public let items: [WatchProgressRecord]
}

public struct WatchlistRecord: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let titleId: TitleItem?
    public let addedAt: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case titleId, addedAt
    }
}

public struct WatchlistResponse: Codable, Sendable {
    public let success: Bool
    public let items: [WatchlistRecord]
}

public struct WatchlistToggleResponse: Codable, Sendable {
    public let success: Bool
    public let saved: Bool
}

// MARK: - Comments & Ratings

public struct CommentItem: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let episodeId: String?
    public let parentId: String?
    public let authorType: String?
    public let displayName: String
    public let house: String?
    public let body: String
    public let timestampSec: Double?
    public let isSpoiler: Bool?
    public let status: String?
    public var likesCount: Int
    public let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case episodeId, parentId, authorType, displayName, house, body
        case timestampSec, isSpoiler, status, likesCount, createdAt
    }

    public var houseKey: HouseKey? {
        guard let house else { return nil }
        return HouseKey(rawValue: house.lowercased())
    }
}

public struct TimelineCommentMarker: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let displayName: String
    public let house: String?
    public let timestampSec: Double
    public let isSpoiler: Bool?
    public let excerpt: String?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case displayName, house, timestampSec, isSpoiler, excerpt
    }
}

public struct CommentsListResponse: Codable, Sendable {
    public let success: Bool
    public let items: [CommentItem]
    public let timelineMarkers: [TimelineCommentMarker]?
}

public struct CreateCommentResponse: Codable, Sendable {
    public let success: Bool
    public let status: String?
    public let message: String?
    public let comment: CommentItem?
}

public struct LikeCommentResponse: Codable, Sendable {
    public let success: Bool
    public let liked: Bool
    public let likesCount: Int
}

public struct SubmitRatingResponse: Codable, Sendable {
    public let success: Bool
    public let score: Int
    public let ratingSummary: RatingSummary
}
