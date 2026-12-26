import Foundation

public enum HouseKey: String, Codable, CaseIterable, Sendable, Identifiable {
    case gryffindor
    case slytherin
    case ravenclaw
    case hufflepuff

    public var id: String { rawValue }

    public var labelFa: String {
        switch self {
        case .gryffindor: return "گریفیندور"
        case .slytherin: return "اسلیترین"
        case .ravenclaw: return "ریونکلاو"
        case .hufflepuff: return "هافلپاف"
        }
    }

    public var mottoFa: String {
        switch self {
        case .gryffindor: return "شجاعت، دلیری و جوانمردی"
        case .slytherin: return "جاه‌طلبی، هوش و تدبیر"
        case .ravenclaw: return "دانایی، خلاقیت و کنجکاوی"
        case .hufflepuff: return "وفاداری، سخت‌کوشی و انصاف"
        }
    }
}

public enum HouseThemeKey: String, Codable, CaseIterable, Sendable, Identifiable {
    case `default`
    case gryffindor
    case slytherin
    case ravenclaw
    case hufflepuff

    public var id: String { rawValue }

    public var labelFa: String {
        switch self {
        case .default: return "طلایی کلاسیک"
        case .gryffindor: return "گریفیندور"
        case .slytherin: return "اسلیترین"
        case .ravenclaw: return "ریونکلاو"
        case .hufflepuff: return "هافلپاف"
        }
    }

    public var accentHex: UInt32 {
        switch self {
        case .default: return 0xD4A84B
        case .gryffindor: return 0xD95B5B
        case .slytherin: return 0x4EC98C
        case .ravenclaw: return 0x6AA4E8
        case .hufflepuff: return 0xE5C158
        }
    }

    public var accentHoverHex: UInt32 {
        switch self {
        case .default: return 0xE3BC68
        case .gryffindor: return 0xEA7575
        case .slytherin: return 0x6AD9A2
        case .ravenclaw: return 0x87B7EF
        case .hufflepuff: return 0xF0D072
        }
    }

    public var houseKey: HouseKey? {
        HouseKey(rawValue: rawValue)
    }

    public static func from(house: HouseKey?) -> HouseThemeKey {
        guard let house else { return .default }
        return HouseThemeKey(rawValue: house.rawValue) ?? .default
    }
}
