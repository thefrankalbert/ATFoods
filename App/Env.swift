import Foundation

enum Env {
    // Backend per build configuration (Project.swift, Info.plist keys): Release = Attabl production (same Supabase
    // as the web dashboard), Debug = a test instance, the local Supabase by default. See README.md.
    static let supabaseURL = URL(string: info("ATFSupabaseURL"))!
    static let supabaseAnonKey = info("ATFSupabaseKey")
    static let accountDeletionURL = URL(string: info("ATFAccountDeletionURL"))!
    /// Explicit per build configuration (Project.swift): YES in Release, NO for the local stack and the tests. Never
    /// guessed from the host name: a custom domain in front of production must not silently drop the captcha sheet.
    static let requiresCaptcha = info("ATFRequiresCaptcha").uppercased() == "YES"

    private static func info(_ key: String) -> String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String, !value.isEmpty else {
            fatalError("\(key) missing from Info.plist: regenerate the project (tuist generate)")
        }
        return value
    }

    /// Test hook, DEBUG builds only: a Release app never reacts to launch arguments.
    static var isUITesting: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("UI_TESTING")
        #else
        false
        #endif
    }
}
