import Foundation

public enum AppConfig {
    public static let appName = "Potterhead Player"
    public static let bundleIdentifier = "ir.potterhead.player"
    public static let defaultBaseURL = URL(string: "https://tv.potterhead.ir")!
    public static let keychainService = "ir.potterhead.player.keychain"
    public static let authTokenAccount = "tv_jwt_token"
    public static let vaultMasterKeyAccount = "vault_aes256_master_key"

    private static let debugServerURLKey = "debug_server_base_url"
    private static let savedUserDefaultsSuite: UserDefaults = .standard

    public static var isDebugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// Reads the configured base server URL.
    /// Production builds strictly connect to https://tv.potterhead.ir.
    /// Debug builds allow overriding via Settings or `POTTERHEAD_SERVER_URL` environment variable.
    public static func currentBaseURL(defaults: UserDefaults = .standard) -> URL {
        #if DEBUG
        if let envValue = ProcessInfo.processInfo.environment["POTTERHEAD_SERVER_URL"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !envValue.isEmpty,
           let envURL = validatedServerURL(envValue) {
            return envURL
        }
        if let stored = defaults.string(forKey: debugServerURLKey),
           let url = validatedServerURL(stored) {
            return url
        }
        #endif
        return defaultBaseURL
    }

    #if DEBUG
    public static func setDebugBaseURL(_ raw: String?, defaults: UserDefaults = .standard) {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            defaults.removeObject(forKey: debugServerURLKey)
            return
        }
        if let valid = validatedServerURL(raw) {
            defaults.set(valid.absoluteString, forKey: debugServerURLKey)
        }
    }
    #endif

    public static func validatedServerURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              components.host?.isEmpty == false else {
            return nil
        }
        // Only allow http for localhost/loopback dev testing
        if scheme == "http" {
            let host = components.host?.lowercased() ?? ""
            guard host == "127.0.0.1" || host == "localhost" || host == "::1" else {
                return nil
            }
        }
        components.path = ""
        components.query = nil
        components.fragment = nil
        return components.url
    }

    public static func applicationSupportDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("PotterheadPlayer", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static func resolveMediaURL(_ rawPath: String?, baseURL: URL) -> URL? {
        guard let raw = rawPath?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if raw.lowercased().hasPrefix("http://") || raw.lowercased().hasPrefix("https://") {
            return URL(string: raw)
        }
        let cleaned = raw.hasPrefix("/") ? String(raw.dropFirst()) : raw
        // Keep query strings intact for signed secure_link URLs
        let baseString = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: "\(baseString)/\(cleaned)")
    }
}
