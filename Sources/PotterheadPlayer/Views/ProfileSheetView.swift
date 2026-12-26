import PotterheadCore
import SwiftUI

struct ProfileSheetView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    @State private var displayName = ""
    @State private var selectedHouse: HouseKey?
    @State private var smsNotify = false
    @State private var savedBanner = false
    @State private var debugURL = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("پروفایل و تنظیمات پلیر")
                    .font(CinemaTheme.vazir(20, weight: .heavy))
                    .foregroundStyle(CinemaTheme.textPrimary)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(CinemaTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            if let phone = env.auth.currentUser?.phoneNumber {
                HStack(spacing: 8) {
                    Image(systemName: "iphone")
                        .foregroundStyle(env.accentColor)
                    Text("شماره حساب:")
                        .font(CinemaTheme.vazir(12.5))
                        .foregroundStyle(CinemaTheme.textSecondary)
                    Text(PhoneUtils.formatDisplayPhone(phone))
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(CinemaTheme.textPrimary)
                        .environment(\.layoutDirection, .leftToRight)
                }
            }

            // Display Name
            VStack(alignment: .leading, spacing: 6) {
                Text("نام نمایشی")
                    .font(CinemaTheme.vazir(12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.textSecondary)
                TextField("نام شما", text: $displayName)
                    .textFieldStyle(.plain)
                    .font(CinemaTheme.vazir(14))
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 8).fill(CinemaTheme.obsidian))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(CinemaTheme.border, lineWidth: 1))
            }

            // Theme Picker (Synced with House palettes)
            VStack(alignment: .leading, spacing: 8) {
                Text("تم گروه هاگوارتز")
                    .font(CinemaTheme.vazir(12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.textSecondary)
                HStack(spacing: 8) {
                    ForEach(HouseThemeKey.allCases) { theme in
                        let active = env.prefs.houseTheme == theme
                        Button {
                            env.prefs.houseTheme = theme
                            if let hk = theme.houseKey {
                                selectedHouse = hk
                            }
                        } label: {
                            VStack(spacing: 5) {
                                Circle()
                                    .fill(CinemaTheme.accent(for: theme))
                                    .frame(width: 24, height: 24)
                                    .overlay(Circle().strokeBorder(Color.white.opacity(active ? 0.9 : 0), lineWidth: 2))
                                Text(theme.labelFa)
                                    .font(CinemaTheme.vazir(10.5, weight: active ? .bold : .medium))
                                    .foregroundStyle(active ? CinemaTheme.textPrimary : CinemaTheme.textSecondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 9)
                                    .fill(active ? CinemaTheme.accent(for: theme).opacity(0.14) : CinemaTheme.obsidian)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(active ? CinemaTheme.accent(for: theme) : CinemaTheme.border, lineWidth: 0.9)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Playback preferences
            VStack(alignment: .leading, spacing: 8) {
                Toggle("اولویت پخش کیفیت HEVC HDR در صورت پشتیبانی مک", isOn: Binding(
                    get: { env.prefs.preferHdr },
                    set: { env.prefs.preferHdr = $0 }
                ))
                Toggle("رد کردن خودکار تیتراژ آغازین", isOn: Binding(
                    get: { env.prefs.autoSkipIntro },
                    set: { env.prefs.autoSkipIntro = $0 }
                ))
                Toggle("پخش خودکار قسمت بعدی", isOn: Binding(
                    get: { env.prefs.autoPlayNext },
                    set: { env.prefs.autoPlayNext = $0 }
                ))
                Toggle("اطلاع‌رسانی پیامکی هنگام انتشار قسمت جدید", isOn: $smsNotify)
            }
            .font(CinemaTheme.vazir(13))
            .toggleStyle(.switch)
            .tint(env.accentColor)

            if let err = env.auth.errorMessage {
                Text(err)
                    .font(CinemaTheme.vazir(12))
                    .foregroundStyle(CinemaTheme.statusError)
            } else if savedBanner {
                Text("تنظیمات با سرور tv.potterhead.ir همگام‌سازی شد.")
                    .font(CinemaTheme.vazir(12))
                    .foregroundStyle(CinemaTheme.statusReady)
            }

            #if DEBUG
            Divider().background(CinemaTheme.border)
            VStack(alignment: .leading, spacing: 6) {
                Text("سرور تست (فقط Debug)")
                    .font(CinemaTheme.vazir(11.5, weight: .semibold))
                    .foregroundStyle(CinemaTheme.textMuted)
                HStack {
                    TextField("https://tv.potterhead.ir", text: $debugURL)
                        .textFieldStyle(.roundedBorder)
                        .environment(\.layoutDirection, .leftToRight)
                    Button("اعمال") {
                        Task { await env.updateDebugServerURL(debugURL) }
                    }
                    .buttonStyle(SecondaryGhostButtonStyle())
                }
            }
            #endif

            Divider().background(CinemaTheme.border)

            HStack {
                Button("خروج از حساب") {
                    env.catalog.clearUserData()
                    env.auth.signOut()
                    dismiss()
                }
                .buttonStyle(SecondaryGhostButtonStyle(borderColor: CinemaTheme.statusError.opacity(0.6)))
                .foregroundStyle(CinemaTheme.statusError)

                Spacer()

                Button("ذخیره و همگام‌سازی") {
                    Task {
                        savedBanner = false
                        let ok = await env.auth.updateProfile(
                            displayName: displayName,
                            house: selectedHouse,
                            smsNotifyEpisodes: smsNotify
                        )
                        if ok { savedBanner = true }
                    }
                }
                .buttonStyle(PrimaryGoldButtonStyle(accent: env.accentColor))
            }
        }
        .padding(26)
        .frame(width: 540)
        .background(CinemaTheme.slate)
        .onAppear {
            displayName = env.auth.currentUser?.displayName ?? ""
            selectedHouse = env.auth.currentUser?.house
            smsNotify = env.auth.currentUser?.smsNotifyEpisodes ?? false
            debugURL = env.api.baseURL.absoluteString
        }
    }
}
