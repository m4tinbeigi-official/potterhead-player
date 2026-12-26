import PotterheadCore
import SwiftUI

struct SubtitleOverlayView: View {
    let engine: PlayerEngine
    let prefs: PlayerPreferences
    let accent: Color

    var body: some View {
        let faText = engine.activeFaSubtitleText()
        let enText = engine.activeEnSubtitleText()

        VStack(spacing: 10) {
            if let entry = engine.glossaryEntry {
                glossaryPopover(entry)
                    .transition(.scale(scale: 0.94).combined(with: .opacity))
            }

            if !enText.isEmpty {
                interactiveEnglishLine(enText)
            }

            if !faText.isEmpty {
                Text(faText)
                    .font(CinemaTheme.vazir(CGFloat(prefs.subtitleFontSize), weight: .semibold))
                    .foregroundStyle(Color(hex: 0xF8F5EE))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.black.opacity(prefs.subtitleBackgroundOpacity))
                    )
                    .shadow(color: .black.opacity(0.9), radius: 4, y: 1)
            }
        }
        .padding(.horizontal, 42)
        .animation(.easeOut(duration: 0.14), value: engine.glossaryEntry?.word)
    }

    private func interactiveEnglishLine(_ text: String) -> some View {
        let lines = text.components(separatedBy: "\n")
        return VStack(spacing: 2) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                let words = line.components(separatedBy: " ").filter { !$0.isEmpty }
                HStack(spacing: 4) {
                    ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                        Button {
                            Task { await engine.lookupWord(word) }
                        } label: {
                            Text(word)
                                .font(.system(size: CGFloat(max(14, prefs.subtitleFontSize * 0.78)), weight: .medium))
                                .foregroundStyle(Color(hex: 0xF5D98E))
                                .underline(false)
                        }
                        .buttonStyle(.plain)
                        .help("کلیک برای نمایش معنی در واژه‌نامه دنیای جادوگری")
                    }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.black.opacity(prefs.subtitleBackgroundOpacity))
        )
        .shadow(color: .black.opacity(0.9), radius: 4, y: 1)
    }

    private func glossaryPopover(_ entry: GlossaryEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(entry.word)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
                    .environment(\.layoutDirection, .leftToRight)
                Spacer()
                Button {
                    engine.dismissGlossary()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(CinemaTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            if entry.found {
                Text(entry.fa)
                    .font(CinemaTheme.vazir(14, weight: .bold))
                    .foregroundStyle(CinemaTheme.textPrimary)
                if let note = entry.note, !note.isEmpty {
                    Text(note)
                        .font(CinemaTheme.vazir(12))
                        .foregroundStyle(CinemaTheme.textSecondary)
                        .lineSpacing(3)
                }
            } else {
                Text("این واژه در واژه‌نامه تخصصی جادوگری ثبت نشده است.")
                    .font(CinemaTheme.vazir(12))
                    .foregroundStyle(CinemaTheme.textSecondary)
            }
        }
        .padding(14)
        .frame(width: 290)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(CinemaTheme.slate.opacity(0.96))
                .shadow(color: .black.opacity(0.6), radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(accent.opacity(0.65), lineWidth: 1)
        )
    }
}
