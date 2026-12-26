import Foundation

public enum PhoneUtils {
    private static let persianDigits: [Character] = ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
    private static let arabicDigits: [Character] = ["٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩"]

    public static func toEnglishDigits(_ input: String) -> String {
        var out = String()
        out.reserveCapacity(input.count)
        for ch in input {
            if let idx = persianDigits.firstIndex(of: ch) {
                out.append(String(idx))
            } else if let idx = arabicDigits.firstIndex(of: ch) {
                out.append(String(idx))
            } else {
                out.append(ch)
            }
        }
        return out
    }

    public static func toPersianDigits(_ input: String) -> String {
        var out = String()
        out.reserveCapacity(input.count)
        for ch in input {
            if let scalar = ch.asciiValue, scalar >= 48 && scalar <= 57 {
                out.append(persianDigits[Int(scalar - 48)])
            } else {
                out.append(ch)
            }
        }
        return out
    }

    /// Normalizes Persian/Arabic digits and Iranian mobile formats to `09XXXXXXXXX`.
    public static func normalizeIranMobile(_ raw: String) -> String {
        let english = toEnglishDigits(raw)
        let digits = english.filter { $0.isNumber && $0.isASCII }
        if digits.hasPrefix("0098") {
            return "0" + digits.dropFirst(4)
        }
        if digits.hasPrefix("98") && digits.count == 12 {
            return "0" + digits.dropFirst(2)
        }
        if digits.hasPrefix("9") && digits.count == 10 {
            return "0" + digits
        }
        return digits
    }

    public static func isValidIranMobile(_ raw: String) -> Bool {
        let normalized = normalizeIranMobile(raw)
        return normalized.count == 11 && normalized.hasPrefix("09") && normalized.allSatisfy { $0.isNumber && $0.isASCII }
    }

    public static func formatDisplayPhone(_ raw: String) -> String {
        let n = normalizeIranMobile(raw)
        guard n.count == 11 else { return n }
        let p1 = n.prefix(4)
        let p2 = n.dropFirst(4).prefix(3)
        let p3 = n.dropFirst(7)
        return "\(p1) \(p2) \(p3)"
    }
}
