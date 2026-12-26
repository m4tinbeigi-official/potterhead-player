import Foundation
import Testing
@testable import PotterheadCore

@Suite("Skip Intro & Credits Markers (Movies and Series)")
struct MarkersAndSkipTests {
    @Test func seriesRecapIntroAndNextEpisode() {
        let markers = EpisodeMarkers(
            recapStart: 0,
            recapEnd: 30,
            introStart: 35,
            introEnd: 115,
            creditsStart: 3400
        )

        #expect(markers.skipAction(at: 10, duration: 3600, hasNextEpisode: true) == SkipMarkerAction(label: "رد کردن خلاصه", targetSec: 30))
        #expect(markers.skipAction(at: 32, duration: 3600, hasNextEpisode: true) == nil)
        #expect(markers.skipAction(at: 60, duration: 3600, hasNextEpisode: true) == SkipMarkerAction(label: "رد کردن تیتراژ", targetSec: 115))
        // Within 1 second of end of intro -> button hides cleanly
        #expect(markers.skipAction(at: 114.5, duration: 3600, hasNextEpisode: true) == nil)
        // Series with next episode lets the "Next Episode" prompt own creditsStart without overlapping skip
        #expect(markers.skipAction(at: 3450, duration: 3600, hasNextEpisode: true) == nil)
    }

    @Test func movieIntroAndEndingCreditsWithAndWithoutPostCredits() {
        let withPostCredits = EpisodeMarkers(
            introStart: 15,
            introEnd: 140,
            creditsStart: 8100,
            creditsEnd: 8460
        )
        #expect(withPostCredits.skipAction(at: 50, duration: 8600, hasNextEpisode: false) == SkipMarkerAction(label: "رد کردن تیتراژ", targetSec: 140))
        #expect(withPostCredits.skipAction(at: 8150, duration: 8600, hasNextEpisode: false) == SkipMarkerAction(label: "رد کردن تیتراژ پایانی", targetSec: 8460))
        #expect(withPostCredits.skipAction(at: 8480, duration: 8600, hasNextEpisode: false) == nil)

        // When creditsEnd is omitted (most movies without post-credits), jump to end of movie
        let withoutPostCredits = EpisodeMarkers(
            introStart: 10,
            introEnd: 120,
            creditsStart: 8100,
            creditsEnd: nil
        )
        #expect(withoutPostCredits.skipAction(at: 8200, duration: 8600, hasNextEpisode: false) == SkipMarkerAction(label: "رد کردن تیتراژ پایانی", targetSec: 8599))
        #expect(withoutPostCredits.skipAction(at: 8599, duration: 8600, hasNextEpisode: false) == nil)
    }

    @Test func invertedMarkersIgnoredAndCreditsEndDecodes() throws {
        let invalid = EpisodeMarkers(recapStart: 50, recapEnd: 20, introStart: 100, introEnd: 90, creditsStart: 500, creditsEnd: 400)
        #expect(invalid.skipAction(at: 30, duration: 1000, hasNextEpisode: false) == nil)
        #expect(invalid.skipAction(at: 95, duration: 1000, hasNextEpisode: false) == nil)
        #expect(invalid.skipAction(at: 550, duration: 1000, hasNextEpisode: false) == nil)

        let json = #"{"recapStart":null,"recapEnd":null,"introStart":12,"introEnd":95.5,"creditsStart":5400,"creditsEnd":5700}"#
        let decoded = try JSONDecoder().decode(EpisodeMarkers.self, from: Data(json.utf8))
        #expect(decoded.introStart == 12)
        #expect(decoded.introEnd == 95.5)
        #expect(decoded.creditsStart == 5400)
        #expect(decoded.creditsEnd == 5700)
    }
}
