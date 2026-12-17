import Foundation

public struct AppSettings: Codable, Equatable {
    public var trigger: TriggerKey = .fn
    public var micDeviceUID: String? = nil
    public var launchAtLogin = false
    public var cleanupEnabled = true
    public var keepAudio = false
    public var onboardingComplete = false

    public init() {}

    private static let key = "akouo.settings"

    public static func load(from defaults: UserDefaults) -> AppSettings {
        guard let data = defaults.data(forKey: key),
              let s = try? JSONDecoder().decode(AppSettings.self, from: data) else { return AppSettings() }
        return s
    }

    public func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}
