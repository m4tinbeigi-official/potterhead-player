import Foundation
import Observation

@MainActor
@Observable
public final class AuthStore {
    public enum SessionState: Equatable {
        case checking
        case signedOut
        case signedIn(TVUser)
    }

    public private(set) var state: SessionState = .checking
    public private(set) var isSubmitting = false
    public private(set) var errorMessage: String?
    public private(set) var infoMessage: String?
    public private(set) var pendingPhone: String?
    public private(set) var otpStep: OTPStep = .enterPhone
    public private(set) var resendCooldownSec = 0

    public enum OTPStep: Equatable {
        case enterPhone
        case enterCode
    }

    public let api: TVAPIClient
    private let secureStore: SecureStore
    private let cachedUserKey = "cached_tv_user_v1"
    private let defaults: UserDefaults
    private var cooldownTask: Task<Void, Never>?

    public var currentUser: TVUser? {
        if case .signedIn(let user) = state { return user }
        return nil
    }

    public var isAuthenticated: Bool {
        currentUser != nil
    }

    public init(
        api: TVAPIClient,
        secureStore: SecureStore = KeychainStore(),
        defaults: UserDefaults = .standard
    ) {
        self.api = api
        self.secureStore = secureStore
        self.defaults = defaults
        self.api.onUnauthorized = { [weak self] in
            Task { @MainActor in
                self?.forceSignOut(reason: "نشست شما منقضی شده است. لطفاً دوباره با پیامک وارد شوید.")
            }
        }
    }

    public func bootstrapSession() async {
        guard let token = secureStore.loadString(account: AppConfig.authTokenAccount), !token.isEmpty else {
            state = .signedOut
            return
        }
        api.setToken(token)

        // Restore cached profile immediately so offline launches still unlock encrypted downloads!
        let cachedUser = loadCachedUser()
        if let cachedUser {
            state = .signedIn(cachedUser)
        }

        do {
            let res = try await api.fetchMe()
            saveCachedUser(res.user)
            state = .signedIn(res.user)
        } catch let err as TVAPIError {
            if err.isUnauthorized {
                forceSignOut(reason: "نشست قبلی منقضی شده است. لطفاً دوباره وارد شوید.")
            } else if cachedUser != nil {
                // Keep signed in offline so user can watch encrypted downloads
                infoMessage = "حالت آفلاین فعال است؛ می‌توانید ویدیوهای دانلودشده را تماشا کنید."
            } else {
                state = .signedOut
                errorMessage = err.localizedDescription
            }
        } catch {
            if cachedUser == nil {
                state = .signedOut
            }
        }
    }

    public func requestOTP(rawPhone: String) async {
        errorMessage = nil
        infoMessage = nil
        let normalized = PhoneUtils.normalizeIranMobile(rawPhone)
        guard PhoneUtils.isValidIranMobile(normalized) else {
            errorMessage = "شماره موبایل معتبر نیست. مثال: 09123456789"
            return
        }

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let res = try await api.requestOTP(phoneNumber: normalized)
            pendingPhone = res.phoneNumber ?? normalized
            otpStep = .enterCode
            infoMessage = res.message ?? "کد تایید به شماره شما پیامک شد."
            startCooldown(seconds: 60)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func verifyOTP(rawCode: String, displayName: String? = nil) async -> TVUser? {
        errorMessage = nil
        infoMessage = nil
        guard let phone = pendingPhone, !phone.isEmpty else {
            otpStep = .enterPhone
            errorMessage = "ابتدا شماره موبایل خود را وارد کنید."
            return nil
        }
        let code = PhoneUtils.toEnglishDigits(rawCode).filter { $0.isNumber && $0.isASCII }
        guard code.count >= 4 && code.count <= 8 else {
            errorMessage = "لطفاً کد تایید پیامک‌شده را کامل وارد کنید."
            return nil
        }

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let cleanName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
            let res = try await api.verifyOTP(
                phoneNumber: phone,
                code: code,
                displayName: (cleanName?.isEmpty == false) ? cleanName : nil
            )
            try secureStore.save(string: res.token, account: AppConfig.authTokenAccount)
            api.setToken(res.token)
            saveCachedUser(res.user)
            state = .signedIn(res.user)
            otpStep = .enterPhone
            pendingPhone = nil
            cooldownTask?.cancel()
            resendCooldownSec = 0
            return res.user
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    public func backToPhoneStep() {
        otpStep = .enterPhone
        errorMessage = nil
        infoMessage = nil
    }

    public func updateProfile(displayName: String?, house: HouseKey?, smsNotifyEpisodes: Bool?) async -> Bool {
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let res = try await api.updateProfile(
                displayName: displayName,
                house: house,
                smsNotifyEpisodes: smsNotifyEpisodes
            )
            saveCachedUser(res.user)
            state = .signedIn(res.user)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    public func signOut() {
        secureStore.delete(account: AppConfig.authTokenAccount)
        defaults.removeObject(forKey: cachedUserKey)
        api.setToken(nil)
        cooldownTask?.cancel()
        resendCooldownSec = 0
        otpStep = .enterPhone
        pendingPhone = nil
        errorMessage = nil
        infoMessage = nil
        state = .signedOut
    }

    public func forceSignOut(reason: String) {
        signOut()
        errorMessage = reason
    }

    public func clearMessages() {
        errorMessage = nil
        infoMessage = nil
    }

    private func startCooldown(seconds: Int) {
        cooldownTask?.cancel()
        resendCooldownSec = seconds
        cooldownTask = Task { @MainActor [weak self] in
            while let self, self.resendCooldownSec > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                self.resendCooldownSec = max(0, self.resendCooldownSec - 1)
            }
        }
    }

    private func saveCachedUser(_ user: TVUser) {
        if let data = try? JSONEncoder().encode(user) {
            defaults.set(data, forKey: cachedUserKey)
        }
    }

    private func loadCachedUser() -> TVUser? {
        guard let data = defaults.data(forKey: cachedUserKey) else { return nil }
        return try? JSONDecoder().decode(TVUser.self, from: data)
    }
}
