import AppKit
import PotterheadCore
import SwiftUI

struct TimelineScrubberView: View {
    let currentTime: Double
    let duration: Double
    let bufferedEnd: Double
    let markers: EpisodeMarkers?
    let commentMarkers: [TimelineCommentMarker]
    let accent: Color
    let spriteProvider: (Double) -> NSImage?
    let onSeek: (Double) -> Void

    @State private var hoverFraction: Double?
    @State private var isDragging = false

    private var activeFraction: Double {
        if isDragging, let hoverFraction { return hoverFraction }
        guard duration > 0 else { return 0 }
        return min(1, max(0, currentTime / duration))
    }

    private var bufferedFraction: Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, bufferedEnd / duration))
    }

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            ZStack(alignment: .leading) {
                // Track + zones
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.20))
                        .frame(height: isDragging || hoverFraction != nil ? 7 : 5)

                    // Buffered
                    Capsule()
                        .fill(Color.white.opacity(0.32))
                        .frame(width: width * bufferedFraction, height: isDragging || hoverFraction != nil ? 7 : 5)

                    // Recap / Intro / Ending Credits subtle markers
                    if duration > 0 {
                        if let rs = markers?.recapStart, let re = markers?.recapEnd, re > rs {
                            zonePill(start: rs, end: re, total: duration, width: width, color: Color(hex: 0x4EC98C).opacity(0.55))
                        }
                        if let isS = markers?.introStart, let isE = markers?.introEnd, isE > isS {
                            zonePill(start: isS, end: isE, total: duration, width: width, color: Color(hex: 0xD4A84B).opacity(0.68))
                        }
                        if let cs = markers?.creditsStart {
                            let ce = (markers?.creditsEnd ?? duration) > cs ? (markers?.creditsEnd ?? duration) : duration
                            if ce > cs {
                                zonePill(start: cs, end: ce, total: duration, width: width, color: Color(hex: 0xB8B2A6).opacity(0.48))
                            }
                        }
                    }

                    // Played
                    Capsule()
                        .fill(accent)
                        .frame(width: width * activeFraction, height: isDragging || hoverFraction != nil ? 7 : 5)

                    // Comment markers
                    if duration > 0 {
                        ForEach(commentMarkers.prefix(40)) { marker in
                            let fx = min(1, max(0, marker.timestampSec / duration))
                            Circle()
                                .fill(CinemaTheme.houseColor(marker.house.flatMap { HouseKey(rawValue: $0) }))
                                .frame(width: 5, height: 5)
                                .offset(x: width * fx - 2.5, y: 0)
                        }
                    }
                }
                .animation(.easeOut(duration: 0.12), value: hoverFraction != nil || isDragging)

                // Thumb handle
                Circle()
                    .fill(accent)
                    .frame(width: isDragging || hoverFraction != nil ? 15 : 11, height: isDragging || hoverFraction != nil ? 15 : 11)
                    .shadow(color: .black.opacity(0.55), radius: 5)
                    .offset(x: max(0, min(width - 12, width * activeFraction - 6)))

                // Hover preview tooltip with sprite crop
                if let f = hoverFraction, duration > 0 {
                    let hoverSec = f * duration
                    let tipX = max(84, min(width - 84, width * f))
                    VStack(spacing: 4) {
                        if let sprite = spriteProvider(hoverSec) {
                            Image(nsImage: sprite)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 152, height: 86)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(accent.opacity(0.65), lineWidth: 1))
                        }
                        Text(Formatters.formatTime(hoverSec))
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(CinemaTheme.textPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(CinemaTheme.obsidian.opacity(0.92)))
                    }
                    .position(x: tipX, y: spriteProvider(hoverSec) != nil ? -52 : -18)
                    .allowsHitTesting(false)
                }
            }
            .frame(height: 24)
            .contentShape(Rectangle())
            .environment(\.layoutDirection, .leftToRight)
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc):
                    hoverFraction = min(1, max(0, loc.x / width))
                case .ended:
                    if !isDragging { hoverFraction = nil }
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isDragging = true
                        hoverFraction = min(1, max(0, value.location.x / width))
                    }
                    .onEnded { value in
                        let f = min(1, max(0, value.location.x / width))
                        isDragging = false
                        hoverFraction = nil
                        if duration > 0 {
                            onSeek(f * duration)
                        }
                    }
            )
        }
        .frame(height: 24)
    }

    private func zonePill(start: Double, end: Double, total: Double, width: CGFloat, color: Color) -> some View {
        let sx = width * max(0, min(1, start / total))
        let ex = width * max(0, min(1, end / total))
        return Capsule()
            .fill(color)
            .frame(width: max(3, ex - sx), height: 5)
            .offset(x: sx)
    }
}
