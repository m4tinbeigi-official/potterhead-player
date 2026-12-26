import Foundation
import Testing
@testable import PotterheadCore

@Suite("Phone and Format Utilities")
struct PhoneAndFormatTests {
    @Test func normalizeIranMobile() {
        #expect(PhoneUtils.normalizeIranMobile("۰۹۱۲۳۴۵۶۷۸۹") == "09123456789")
        #expect(PhoneUtils.normalizeIranMobile("٠٩١٢٣٤٥٦٧٨٩") == "09123456789")
        #expect(PhoneUtils.normalizeIranMobile("+98 912 345 6789") == "09123456789")
        #expect(PhoneUtils.normalizeIranMobile("00989123456789") == "09123456789")
        #expect(PhoneUtils.normalizeIranMobile("9123456789") == "09123456789")
        #expect(PhoneUtils.isValidIranMobile("۰۹۳۵ ۱۲۳ ۴۵۶۷"))
        #expect(!PhoneUtils.isValidIranMobile("08123456789"))
        #expect(!PhoneUtils.isValidIranMobile("09123"))
        #expect(PhoneUtils.formatDisplayPhone("09123456789") == "0912 345 6789")
    }

    @Test func formatters() {
        #expect(Formatters.formatTime(0) == "0:00")
        #expect(Formatters.formatTime(75) == "1:15")
        #expect(Formatters.formatTime(3725) == "1:02:05")
        #expect(Formatters.formatBytes(0) == "۰ بایت")
        #expect(Formatters.formatBytes(5 * 1024 * 1024).contains("مگابایت"))
        #expect(Formatters.formatDurationLabelFa(5400) == "۱ ساعت و ۳۰ دقیقه")
        #expect(Formatters.titleTypeFa("series") == "سریال")
        #expect(Formatters.titleTypeFa("movie") == "فیلم سینمایی")
    }

    @Test func urlValidationAndResolution() {
        #expect(AppConfig.validatedServerURL("https://tv.potterhead.ir") != nil)
        #expect(AppConfig.validatedServerURL("http://127.0.0.1:5055") != nil)
        #expect(AppConfig.validatedServerURL("http://example.com") == nil)
        #expect(AppConfig.validatedServerURL("ftp://tv.potterhead.ir") == nil)

        let base = URL(string: "https://tv.potterhead.ir")!
        let resolved = AppConfig.resolveMediaURL("/hls/ep1/master.m3u8?md5=abc&expires=999", baseURL: base)
        #expect(resolved?.absoluteString == "https://tv.potterhead.ir/hls/ep1/master.m3u8?md5=abc&expires=999")

        let absolute = AppConfig.resolveMediaURL("https://cdn.example.com/a.jpg", baseURL: base)
        #expect(absolute?.absoluteString == "https://cdn.example.com/a.jpg")
    }
}
