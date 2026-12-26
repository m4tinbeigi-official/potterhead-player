import Foundation

public struct VTTCue: Equatable, Sendable, Identifiable {
    public var id: String { "\(startSec)-\(endSec)-\(text.hashValue)" }
    public let startSec: Double
    public let endSec: Double
    public let text: String

    public init(startSec: Double, endSec: Double, text: String) {
        self.startSec = startSec
        self.endSec = endSec
        self.text = text
    }
}

public struct SpriteCue: Equatable, Sendable {
    public let startSec: Double
    public let endSec: Double
    public let x: Int
    public let y: Int
    public let width: Int
    public let height: Int
    public let file: String

    public init(startSec: Double, endSec: Double, x: Int, y: Int, width: Int, height: Int, file: String) {
        self.startSec = startSec
        self.endSec = endSec
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.file = file
    }
}

public enum VTTParser {
    public static func parseTimestamp(_ raw: String) -> Double {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        let parts = cleaned.split(separator: ":").compactMap { Double($0) }
        if parts.count == 3 {
            return parts[0] * 3600 + parts[1] * 60 + parts[2]
        } else if parts.count == 2 {
            return parts[0] * 60 + parts[1]
        }
        return 0
    }

    public static func parseCues(from rawContent: String) -> [VTTCue] {
        let normalized = rawContent
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let blocks = normalized.components(separatedBy: "\n\n")
        var cues: [VTTCue] = []
        cues.reserveCapacity(blocks.count)

        for block in blocks {
            let lines = block.components(separatedBy: "\n")
            guard let timeIdx = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
            let halves = lines[timeIdx].components(separatedBy: "-->")
            guard halves.count >= 2 else { continue }
            let startSec = parseTimestamp(halves[0])
            let endToken = halves[1]
                .trimmingCharacters(in: .whitespaces)
                .components(separatedBy: .whitespaces)
                .first ?? ""
            let endSec = parseTimestamp(endToken)
            guard endSec >= startSec else { continue }

            let bodyLines = lines[(timeIdx + 1)...].joined(separator: "\n")
            let stripped = stripHTMLTags(bodyLines).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !stripped.isEmpty else { continue }
            cues.append(VTTCue(startSec: startSec, endSec: endSec, text: stripped))
        }

        return cues.sorted {
            if $0.startSec != $1.startSec { return $0.startSec < $1.startSec }
            return $0.endSec < $1.endSec
        }
    }

    public static func parseSprites(from rawContent: String) -> [SpriteCue] {
        let normalized = rawContent
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let blocks = normalized.components(separatedBy: "\n\n")
        var sprites: [SpriteCue] = []
        let pattern = #"^([^#]+)#xywh=(\d+),(\d+),(\d+),(\d+)$"#
        let regex = try? NSRegularExpression(pattern: pattern)

        for block in blocks {
            let lines = block
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard let timeIdx = lines.firstIndex(where: { $0.contains("-->") }),
                  timeIdx + 1 < lines.count else { continue }
            let halves = lines[timeIdx].components(separatedBy: "-->")
            guard halves.count >= 2 else { continue }
            let startSec = parseTimestamp(halves[0])
            let endToken = halves[1]
                .trimmingCharacters(in: .whitespaces)
                .components(separatedBy: .whitespaces)
                .first ?? ""
            let endSec = parseTimestamp(endToken)
            let ref = lines[timeIdx + 1]
            let range = NSRange(ref.startIndex..<ref.endIndex, in: ref)
            guard let match = regex?.firstMatch(in: ref, range: range),
                  match.numberOfRanges == 6,
                  let rFile = Range(match.range(at: 1), in: ref),
                  let rx = Range(match.range(at: 2), in: ref),
                  let ry = Range(match.range(at: 3), in: ref),
                  let rw = Range(match.range(at: 4), in: ref),
                  let rh = Range(match.range(at: 5), in: ref),
                  let x = Int(ref[rx]),
                  let y = Int(ref[ry]),
                  let w = Int(ref[rw]),
                  let h = Int(ref[rh]) else { continue }

            sprites.append(SpriteCue(
                startSec: startSec,
                endSec: endSec,
                x: x,
                y: y,
                width: w,
                height: h,
                file: String(ref[rFile])
            ))
        }

        return sprites.sorted { $0.startSec < $1.startSec }
    }

    public static func activeCueText(in cues: [VTTCue], at timeSec: Double) -> String {
        guard !cues.isEmpty else { return "" }
        // Fast scan near matching start window (handles overlapping cues cleanly)
        var matches: [String] = []
        var low = 0
        var high = cues.count
        while low < high {
            let mid = (low + high) / 2
            if cues[mid].startSec <= timeSec {
                low = mid + 1
            } else {
                high = mid
            }
        }
        // Check backward up to 6 cues for overlapping lines
        let startIdx = max(0, low - 6)
        for idx in startIdx..<low {
            let cue = cues[idx]
            if timeSec >= cue.startSec && timeSec <= cue.endSec {
                matches.append(cue.text)
            }
        }
        return matches.joined(separator: "\n")
    }

    public static func findSprite(in sprites: [SpriteCue], at timeSec: Double) -> SpriteCue? {
        guard !sprites.isEmpty else { return nil }
        var low = 0
        var high = sprites.count
        while low < high {
            let mid = (low + high) / 2
            if sprites[mid].startSec <= timeSec {
                low = mid + 1
            } else {
                high = mid
            }
        }
        let candidate = max(0, low - 1)
        let s = sprites[candidate]
        if timeSec >= s.startSec && timeSec <= s.endSec + 0.5 {
            return s
        }
        return candidate < sprites.count ? sprites[candidate] : nil
    }

    private static func stripHTMLTags(_ input: String) -> String {
        var result = ""
        result.reserveCapacity(input.count)
        var inTag = false
        for ch in input {
            if ch == "<" {
                inTag = true
            } else if ch == ">" {
                inTag = false
            } else if !inTag {
                result.append(ch)
            }
        }
        return result
    }
}
