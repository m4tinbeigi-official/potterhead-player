import PotterheadCore
import SwiftUI

struct XRayPanelView: View {
    let engine: PlayerEngine
    let prefs: PlayerPreferences
    let baseURL: URL
    let accent: Color
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(accent)
                    Text("X-Ray صحنه")
                        .font(CinemaTheme.vazir(15, weight: .heavy))
                        .foregroundStyle(CinemaTheme.textPrimary)
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(CinemaTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            Toggle("نمایش نکات دارای اسپویلر", isOn: Binding(
                get: { prefs.allowSpoilersXRay },
                set: { prefs.allowSpoilersXRay = $0 }
            ))
            .font(CinemaTheme.vazir(11.5))
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(accent)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    let active = engine.activeXRayEntries.filter { entry in
                        prefs.allowSpoilersXRay || (entry.spoilerLevel ?? "none") == "none"
                    }

                    if active.isEmpty {
                        Text("در این لحظه نکته X-Ray فعالی وجود ندارد.")
                            .font(CinemaTheme.vazir(12))
                            .foregroundStyle(CinemaTheme.textSecondary)
                            .padding(.vertical, 10)
                    } else {
                        ForEach(active) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    BadgePill(text: item.kindLabelFa, foreground: CinemaTheme.obsidian, background: accent, border: .clear)
                                    if (item.spoilerLevel ?? "none") != "none" {
                                        BadgePill(text: "اسپویلر", foreground: CinemaTheme.statusWarn)
                                    }
                                    Spacer()
                                    Text(Formatters.formatTime(item.startSec))
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(CinemaTheme.textMuted)
                                }
                                Text(item.titleFa)
                                    .font(CinemaTheme.vazir(13.5, weight: .bold))
                                    .foregroundStyle(CinemaTheme.textPrimary)
                                Text(item.bodyFa)
                                    .font(CinemaTheme.vazir(12))
                                    .foregroundStyle(CinemaTheme.textSecondary)
                                    .lineSpacing(3)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 10).fill(CinemaTheme.surface.opacity(0.85)))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(accent.opacity(0.35), lineWidth: 0.7))
                        }
                    }

                    if let cast = engine.watchData?.cast, !cast.isEmpty {
                        Divider().background(CinemaTheme.border)
                        Text("بازیگران این قسمت")
                            .font(CinemaTheme.vazir(13, weight: .bold))
                            .foregroundStyle(CinemaTheme.textPrimary)

                        ForEach(cast.prefix(12)) { c in
                            if let person = c.personId {
                                HStack(spacing: 10) {
                                    RemoteArtworkView(
                                        url: AppConfig.resolveMediaURL(person.profileLocal, baseURL: baseURL),
                                        fallbackTitle: person.nameFa,
                                        cornerRadius: 18
                                    )
                                    .frame(width: 36, height: 36)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(person.nameFa)
                                            .font(CinemaTheme.vazir(12, weight: .semibold))
                                            .foregroundStyle(CinemaTheme.textPrimary)
                                        Text(c.characterId?.nameFa ?? c.roleFa ?? "")
                                            .font(CinemaTheme.vazir(11))
                                            .foregroundStyle(CinemaTheme.textSecondary)
                                    }
                                    Spacer()
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 300)
        .background(CinemaTheme.slate.opacity(0.92))
        .overlay(alignment: .leading) {
            Rectangle().fill(CinemaTheme.border.opacity(0.8)).frame(width: 1)
        }
    }
}
