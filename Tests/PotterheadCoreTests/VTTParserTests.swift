import Testing
@testable import PotterheadCore

@Suite("WebVTT and Sprite Parser")
struct VTTParserTests {
    @Test func parseCuesAndOverlapLookup() {
        let vtt = """
        \u{FEFF}WEBVTT

        1
        00:00:01.000 --> 00:00:05.000 align:center
        <i>به هاگوارتز</i> خوش آمدید.

        2
        00:00:03.500 --> 00:00:07.000
        چوبدستی آماده است!

        3
        01:02:03,250 --> 01:02:05,500
        پایان بخش اول
        """
        let cues = VTTParser.parseCues(from: vtt)
        #expect(cues.count == 3)
        #expect(cues[0].text == "به هاگوارتز خوش آمدید.")
        #expect(VTTParser.activeCueText(in: cues, at: 2.0) == "به هاگوارتز خوش آمدید.")
        #expect(VTTParser.activeCueText(in: cues, at: 4.0) == "به هاگوارتز خوش آمدید.\nچوبدستی آماده است!")
        #expect(VTTParser.activeCueText(in: cues, at: 3724.0) == "پایان بخش اول")
        #expect(VTTParser.activeCueText(in: cues, at: 100.0) == "")
    }

    @Test func parseSprites() {
        let vtt = """
        WEBVTT

        00:00:00.000 --> 00:00:10.000
        sprites.jpg#xywh=0,0,160,90

        00:00:10.000 --> 00:00:20.000
        sprites.jpg#xywh=160,0,160,90
        """
        let sprites = VTTParser.parseSprites(from: vtt)
        #expect(sprites.count == 2)
        #expect(VTTParser.findSprite(in: sprites, at: 3.0)?.x == 0)
        #expect(VTTParser.findSprite(in: sprites, at: 15.0)?.x == 160)
        #expect(VTTParser.findSprite(in: sprites, at: 15.0)?.width == 160)
    }
}
