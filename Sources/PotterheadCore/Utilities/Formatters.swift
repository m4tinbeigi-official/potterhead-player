import Foundation

public enum Formatters {
    public static func formatTime(_ seconds: Double) -> String {
        let safe = seconds.isFinite && seconds > 0 ? Int(seconds.rounded(.down)) : 0
        let h = safe / 3600
        let m = (safe % 3600) / 60
        let s = safe % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    public static func formatTimePersian(_ seconds: Double) -> String {
        PhoneUtils.toPersianDigits(formatTime(seconds))
    }

    public static func formatDurationLabelFa(_ seconds: Double?) -> String {
        guard let seconds, seconds > 0 else { return "" }
        let totalMin = max(1, Int((seconds / 60).rounded()))
        let h = totalMin / 60
        let m = totalMin % 60
        if h > 0 && m > 0 {
            return "\(PhoneUtils.toPersianDigits("\(h)")) ساعت و \(PhoneUtils.toPersianDigits("\(m)")) دقیقه"
        } else if h > 0 {
            return "\(PhoneUtils.toPersianDigits("\(h)")) ساعت"
        }
        return "\(PhoneUtils.toPersianDigits("\(m)")) دقیقه"
    }

    public static func formatBytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "۰ بایت" }
        let units = ["بایت", "کیلوبایت", "مگابایت", "گیگابایت", "ترابایت"]
        var value = Double(bytes)
        var idx = 0
        while value >= 1024 && idx < units.count - 1 {
            value /= 1024
            idx += 1
        }
        let num = value >= 100 ? String(format: "%.0f", value) : String(format: "%.1f", value)
        return "\(PhoneUtils.toPersianDigits(num)) \(units[idx])"
    }

    public static func titleStatusFa(_ status: String?) -> String {
        switch status {
        case "announced": return "معرفی‌شده"
        case "in_production": return "در حال تولید"
        case "airing": return "در حال پخش"
        case "ended": return "پایان‌یافته"
        case "released": return "منتشرشده"
        default: return ""
        }
    }

    public static func titleTypeFa(_ type: String?) -> String {
        switch type {
        case "series": return "سریال"
        case "movie": return "فیلم سینمایی"
        case "documentary": return "مستند"
        case "trailer": return "تریلر"
        case "bts": return "پشت‌صحنه"
        case "special": return "ویژه‌برنامه"
        default: return "اثر جادویی"
        }
    }

    public static func formatDateFa(_ iso: String?) -> String {
        guard let iso, !iso.isEmpty else { return "" }
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let f2 = ISO8601DateFormatter()
        guard let date = f1.date(from: iso) ?? f2.date(from: iso) else { return "" }
        let out = DateFormatter()
        out.locale = Locale(identifier: "fa_IR")
        out.calendar = Calendar(identifier: .persian)
        out.dateStyle = .medium
        out.timeStyle = .none
        return out.string(from: date)
    }

    public static func formatScore(_ score: Double) -> String {
        PhoneUtils.toPersianDigits(String(format: "%.1f", score))
    }
}
