import Foundation
import Observation

@MainActor
@Observable
public final class PlayerPreferences {
    private let defaults: UserDefaults

    public var houseTheme: HouseThemeKey {
        didSet { save() }
    }
    public var preferHdr: Bool {
        didSet { save() }
    }
    public var autoSkipIntro: Bool {
        didSet { save() }
    }
    public var autoPlayNext: Bool {
        didSet { save() }
    }
    public var subtitlesEnabledFa: Bool {
        didSet { save() }
    }
    public var subtitlesEnabledEn: Bool {
        didSet { save() }
    }
    public var subtitleFontSize: Double {
        didSet { save() }
    }
    public var subtitleBackgroundOpacity: Double {
        didSet { save() }
    }
    public var subtitleDelaySec: Double {
        didSet { save() }
    }
    public var allowSpoilersXRay: Bool {
        didSet { save() }
    }
    public var defaultPlaybackRate: Double {
        didSet { save() }
    }

    private struct Stored: Codable {
        var houseTheme: String
        var preferHdr: Bool
        var autoSkipIntro: Bool
        var autoPlayNext: Bool
        var subtitlesEnabledFa: Bool
        var subtitlesEnabledEn: Bool
        var subtitleFontSize: Double
        var subtitleBackgroundOpacity: Double
        var subtitleDelaySec: Double
        var allowSpoilersXRay: Bool
        var defaultPlaybackRate: Double
    }

    private let key = "potterhead_player_prefs_v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
           let s = try? JSONDecoder().decode(Stored.self, from: data) {
            self.houseTheme = HouseThemeKey(rawValue: s.houseTheme) ?? .default
            self.preferHdr = s.preferHdr
            self.autoSkipIntro = s.autoSkipIntro
            self.autoPlayNext = s.autoPlayNext
            self.subtitlesEnabledFa = s.subtitlesEnabledFa
            self.subtitlesEnabledEn = s.subtitlesEnabledEn
            self.subtitleFontSize = min(40, max(16, s.subtitleFontSize))
            self.subtitleBackgroundOpacity = min(0.95, max(0, s.subtitleBackgroundOpacity))
            self.subtitleDelaySec = min(10, max(-10, s.subtitleDelaySec))
            self.allowSpoilersXRay = s.allowSpoilersXRay
            self.defaultPlaybackRate = min(2.0, max(0.5, s.defaultPlaybackRate))
        } else {
            self.houseTheme = .default
            self.preferHdr = true
            self.autoSkipIntro = false
            self.autoPlayNext = true
            self.subtitlesEnabledFa = true
            self.subtitlesEnabledEn = false
            self.subtitleFontSize = 24
            self.subtitleBackgroundOpacity = 0.62
            self.subtitleDelaySec = 0
            self.allowSpoilersXRay = false
            self.defaultPlaybackRate = 1.0
        }
    }

    private func save() {
        let s = Stored(
            houseTheme: houseTheme.rawValue,
            preferHdr: preferHdr,
            autoSkipIntro: autoSkipIntro,
            autoPlayNext: autoPlayNext,
            subtitlesEnabledFa: subtitlesEnabledFa,
            subtitlesEnabledEn: subtitlesEnabledEn,
            subtitleFontSize: subtitleFontSize,
            subtitleBackgroundOpacity: subtitleBackgroundOpacity,
            subtitleDelaySec: subtitleDelaySec,
            allowSpoilersXRay: allowSpoilersXRay,
            defaultPlaybackRate: defaultPlaybackRate
        )
        if let data = try? JSONEncoder().encode(s) {
            defaults.set(data, forKey: key)
        }
    }

    public func syncThemeFromUser(_ user: TVUser?) {
        guard let house = user?.house else { return }
        if houseTheme == .default {
            houseTheme = HouseThemeKey.from(house: house)
        }
    }
}
