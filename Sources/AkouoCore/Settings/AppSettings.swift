import Foundation

public struct AppSettings: Codable, Equatable, Sendable {
    public var trigger: TriggerKey = .fn
    public var micDeviceUID: String? = nil
    public var launchAtLogin = false
    public var cleanupEnabled = true
    public var keepAudio = false
    public var onboardingComplete = false
    public var vocabulary: [VocabularyEntry] = []
    public var asrModel: ASRModelChoice = .parakeetV2
    public var appAwareFormatting = true
    public var appStyleOverrides: [String: AppFormattingStyle] = [:]

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case trigger, micDeviceUID, launchAtLogin, cleanupEnabled, keepAudio, onboardingComplete
        case vocabulary, asrModel, appAwareFormatting, appStyleOverrides
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        trigger = try c.decodeIfPresent(TriggerKey.self, forKey: .trigger) ?? .fn
        micDeviceUID = try c.decodeIfPresent(String.self, forKey: .micDeviceUID)
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        cleanupEnabled = try c.decodeIfPresent(Bool.self, forKey: .cleanupEnabled) ?? true
        keepAudio = try c.decodeIfPresent(Bool.self, forKey: .keepAudio) ?? false
        onboardingComplete = try c.decodeIfPresent(Bool.self, forKey: .onboardingComplete) ?? false
        vocabulary = try c.decodeIfPresent([VocabularyEntry].self, forKey: .vocabulary) ?? []
        asrModel = try c.decodeIfPresent(ASRModelChoice.self, forKey: .asrModel) ?? .parakeetV2
        appAwareFormatting = try c.decodeIfPresent(Bool.self, forKey: .appAwareFormatting) ?? true
        appStyleOverrides = try c.decodeIfPresent([String: AppFormattingStyle].self, forKey: .appStyleOverrides) ?? [:]
    }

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
