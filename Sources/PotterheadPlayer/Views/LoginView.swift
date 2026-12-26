import PotterheadCore
import SwiftUI

struct LoginView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var phoneInput = ""
    @State private var codeInput = ""
    @State private var displayNameInput = ""
    @State private var showDebugServer = false
    @State private var debugURLInput = ""
    @FocusState private var phoneFocused: Bool
    @FocusState private var codeFocused: Bool

    var body: some View {
        ZStack {
            // Cinematic obsidian canvas with warm subtle candlelit radial glow
            RadialGradient(
                colors: [
                    env.accentColor.opacity(0.18),
                    CinemaTheme.slate.opacity(0.95),
                    CinemaTheme.obsidian,
                ],
                center: UnitPoint(x: 0.5, y: 0.28),
                startRadius: 20,
                endRadius: 680
            )
            .ignoresSafeArea()

            // Subtle top-right and bottom-left arcane ring texture
            Circle()
                .strokeBorder(env.accentColor.opacity(0.08), lineWidth: 1)
                .frame(width: 680, height: 680)
                .blur(radius: 0.5)
            Circle()
                .strokeBorder(env.accentColor.opacity(0.05), lineWidth: 1)
                .frame(width: 920, height: 920)

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    #if DEBUG
                    Button {
                        debugURLInput = env.api.baseURL.absoluteString
                        showDebugServer.toggle()
                    } label: {
                        Label("سرور تست", systemImage: "server.rack")
                            .font(CinemaTheme.vazir(12, weight: .medium))
                            .foregroundStyle(CinemaTheme.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(CinemaTheme.surface.opacity(0.7)))
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showDebugServer, arrowEdge: .bottom) {
                        debugServerPopover
                    }
                    #endif
                }
                .padding(.horizontal, 28)
                .padding(.top, 28)

                Spacer()

                VStack(spacing: 24) {
                    VStack(spacing: 14) {
                        BrandCrest(size: 76, accent: env.accentColor)
                        Text("Potterhead Player")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(CinemaTheme.textPrimary)
                            .tracking(0.4)
                        Text("سینمای اختصاصی دنیای جادوگری هری پاتر")
                            .font(CinemaTheme.vazir(14, weight: .medium))
                            .foregroundStyle(CinemaTheme.textSecondary)
                    }

                    // Main Auth Card
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 10) {
                            Image(systemName: env.auth.otpStep == .enterPhone ? "iphone.and.arrow.forward" : "message.badge.filled.fill")
                                .foregroundStyle(env.accentColor)
                                .font(.system(size: 16, weight: .semibold))
                            Text(env.auth.otpStep == .enterPhone ? "ورود با شماره موبایل" : "تایید کد پیامکی")
                                .font(CinemaTheme.vazir(17, weight: .bold))
                                .foregroundStyle(CinemaTheme.textPrimary)
                        }

                        if env.auth.otpStep == .enterPhone {
                            phoneStepView
                        } else {
                            codeStepView
                        }
                    }
                    .padding(28)
                    .frame(width: 430)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(CinemaTheme.slate.opacity(0.88))
                            .shadow(color: .black.opacity(0.5), radius: 28, y: 14)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(CinemaTheme.border.opacity(0.85), lineWidth: 1)
                    )

                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(env.accentColor.opacity(0.85))
                        Text("اتصال امن به tv.potterhead.ir و ذخیره نشست در Keychain مک")
                            .font(CinemaTheme.vazir(12))
                            .foregroundStyle(CinemaTheme.textMuted)
                    }
                }

                Spacer()
                Spacer().frame(height: 24)
            }
        }
        .onAppear {
            phoneFocused = true
        }
    }

    private var phoneStepView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("برای دسترسی به فیلم‌ها، سریال‌ها، دانلود آفلاین و همگام‌سازی ادامه تماشا با سایت، شماره موبایل خود را وارد کنید تا کد ورود پیامک شود.")
                .font(CinemaTheme.vazir(13))
                .foregroundStyle(CinemaTheme.textSecondary)
                .lineSpacing(4)

            VStack(alignment: .leading, spacing: 8) {
                Text("شماره موبایل")
                    .font(CinemaTheme.vazir(12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.textSecondary)
                TextField("09123456789", text: $phoneInput)
                    .textFieldStyle(.plain)
                    .font(.system(size: 18, weight: .medium, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .environment(\.layoutDirection, .leftToRight)
                    .focused($phoneFocused)
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(CinemaTheme.obsidian)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(phoneFocused ? env.accentColor : CinemaTheme.border, lineWidth: 1.2)
                    )
                    .onSubmit {
                        submitPhone()
                    }
            }

            feedbackBanner

            Button {
                submitPhone()
            } label: {
                HStack(spacing: 8) {
                    if env.auth.isSubmitting {
                        ProgressView().controlSize(.small).tint(CinemaTheme.obsidian)
                    }
                    Text(env.auth.isSubmitting ? "در حال ارسال پیامک..." : "دریافت کد تایید پیامکی")
                }
            }
            .buttonStyle(PrimaryGoldButtonStyle(accent: env.accentColor, fullWidth: true))
            .disabled(env.auth.isSubmitting)
        }
    }

    private var codeStepView: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let phone = env.auth.pendingPhone {
                Text("کد تایید ارسال‌شده به شماره \(PhoneUtils.formatDisplayPhone(phone)) را وارد کنید.")
                    .font(CinemaTheme.vazir(13))
                    .foregroundStyle(CinemaTheme.textSecondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("کد تایید ۶ رقمی")
                    .font(CinemaTheme.vazir(12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.textSecondary)
                TextField("123456", text: $codeInput)
                    .textFieldStyle(.plain)
                    .font(.system(size: 22, weight: .bold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .environment(\.layoutDirection, .leftToRight)
                    .focused($codeFocused)
                    .padding(.horizontal, 14)
                    .frame(height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(CinemaTheme.obsidian)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(codeFocused ? env.accentColor : CinemaTheme.border, lineWidth: 1.2)
                    )
                    .onSubmit {
                        submitCode()
                    }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("نام نمایشی (اختیاری)")
                    .font(CinemaTheme.vazir(12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.textSecondary)
                TextField("نام شما در کنار دیدگاه‌ها", text: $displayNameInput)
                    .textFieldStyle(.plain)
                    .font(CinemaTheme.vazir(14))
                    .padding(.horizontal, 14)
                    .frame(height: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(CinemaTheme.obsidian)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(CinemaTheme.border, lineWidth: 1)
                    )
            }

            feedbackBanner

            Button {
                submitCode()
            } label: {
                HStack(spacing: 8) {
                    if env.auth.isSubmitting {
                        ProgressView().controlSize(.small).tint(CinemaTheme.obsidian)
                    }
                    Text(env.auth.isSubmitting ? "در حال بررسی کد..." : "ورود به پلیر")
                }
            }
            .buttonStyle(PrimaryGoldButtonStyle(accent: env.accentColor, fullWidth: true))
            .disabled(env.auth.isSubmitting)

            HStack {
                Button("ویرایش شماره موبایل") {
                    codeInput = ""
                    env.auth.backToPhoneStep()
                    phoneFocused = true
                }
                .buttonStyle(.plain)
                .font(CinemaTheme.vazir(12, weight: .medium))
                .foregroundStyle(CinemaTheme.textSecondary)

                Spacer()

                Button(
                    env.auth.resendCooldownSec > 0
                        ? "ارسال مجدد تا \(PhoneUtils.toPersianDigits("\(env.auth.resendCooldownSec)")) ثانیه"
                        : "ارسال مجدد کد"
                ) {
                    Task {
                        await env.auth.requestOTP(rawPhone: env.auth.pendingPhone ?? phoneInput)
                    }
                }
                .buttonStyle(.plain)
                .font(CinemaTheme.vazir(12, weight: .semibold))
                .foregroundStyle(env.auth.resendCooldownSec > 0 ? CinemaTheme.textMuted : env.accentColor)
                .disabled(env.auth.resendCooldownSec > 0 || env.auth.isSubmitting)
            }
        }
        .onAppear {
            codeFocused = true
        }
    }

    @ViewBuilder
    private var feedbackBanner: some View {
        if let err = env.auth.errorMessage {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle.fill")
                Text(err)
                    .font(CinemaTheme.vazir(12, weight: .medium))
            }
            .foregroundStyle(CinemaTheme.statusError)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(CinemaTheme.statusError.opacity(0.12)))
        } else if let info = env.auth.infoMessage {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                Text(info)
                    .font(CinemaTheme.vazir(12, weight: .medium))
            }
            .foregroundStyle(CinemaTheme.statusReady)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(CinemaTheme.statusReady.opacity(0.12)))
        }
    }

    private var debugServerPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("آدرس سرور (فقط حالت Debug)")
                .font(CinemaTheme.vazir(13, weight: .bold))
            TextField("http://127.0.0.1:5055", text: $debugURLInput)
                .textFieldStyle(.roundedBorder)
                .environment(\.layoutDirection, .leftToRight)
                .frame(width: 260)
            HStack {
                Button("پیش‌فرض (tv.potterhead.ir)") {
                    debugURLInput = AppConfig.defaultBaseURL.absoluteString
                    Task {
                        await env.updateDebugServerURL("")
                        showDebugServer = false
                    }
                }
                .buttonStyle(.borderless)
                Spacer()
                Button("ذخیره") {
                    Task {
                        await env.updateDebugServerURL(debugURLInput)
                        showDebugServer = false
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func submitPhone() {
        Task {
            await env.auth.requestOTP(rawPhone: phoneInput)
            if env.auth.otpStep == .enterCode {
                codeFocused = true
            }
        }
    }

    private func submitCode() {
        Task {
            if let user = await env.auth.verifyOTP(rawCode: codeInput, displayName: displayNameInput) {
                env.prefs.syncThemeFromUser(user)
                await env.syncQueue.flush()
                await env.catalog.loadHome()
            }
        }
    }
}
