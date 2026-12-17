import Foundation

public struct AppSettings: Codable, Equatable, Sendable {
    public var trigger: TriggerKey = .fn
    public var voiceEditTrigger: TriggerKey? = .rightOption
    public var micDeviceUID: String? = nil
    public var launchAtLogin = false
    public var cleanupEnabled = true
    public var keepAudio = false
    public var onboardingComplete = false
    public var vocabulary: [VocabularyEntry] = []
    public var asrModel: ASRModelChoice = .parakeetV2
    public var appAwareFormatting = true
    public var appStyleOverrides: [String: AppFormattingStyle] = [:]
    public var livePreviewEnabled = true

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case trigger, voiceEditTrigger, micDeviceUID, launchAtLogin, cleanupEnabled, keepAudio, onboardingComplete
        case vocabulary, asrModel, appAwareFormatting, appStyleOverrides, livePreviewEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        trigger = try c.decodeIfPresent(TriggerKey.self, forKey: .trigger) ?? .fn
        if c.contains(.voiceEditTrigger) {
            voiceEditTrigger = try c.decodeIfPresent(TriggerKey.self, forKey: .voiceEditTrigger)
        } else {
            voiceEditTrigger = trigger == .rightOption ? nil : .rightOption
        }
        micDeviceUID = try c.decodeIfPresent(String.self, forKey: .micDeviceUID)
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        cleanupEnabled = try c.decodeIfPresent(Bool.self, forKey: .cleanupEnabled) ?? true
        keepAudio = try c.decodeIfPresent(Bool.self, forKey: .keepAudio) ?? false
        onboardingComplete = try c.decodeIfPresent(Bool.self, forKey: .onboardingComplete) ?? false
        vocabulary = try c.decodeIfPresent([VocabularyEntry].self, forKey: .vocabulary) ?? []
        asrModel = try c.decodeIfPresent(ASRModelChoice.self, forKey: .asrModel) ?? .parakeetV2
        appAwareFormatting = try c.decodeIfPresent(Bool.self, forKey: .appAwareFormatting) ?? true
        appStyleOverrides = try c.decodeIfPresent([String: AppFormattingStyle].self, forKey: .appStyleOverrides) ?? [:]
        livePreviewEnabled = try c.decodeIfPresent(Bool.self, forKey: .livePreviewEnabled) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(trigger, forKey: .trigger)
        try c.encode(voiceEditTrigger, forKey: .voiceEditTrigger) // preserves explicit `null` when turned Off
        try c.encodeIfPresent(micDeviceUID, forKey: .micDeviceUID)
        try c.encode(launchAtLogin, forKey: .launchAtLogin)
        try c.encode(cleanupEnabled, forKey: .cleanupEnabled)
        try c.encode(keepAudio, forKey: .keepAudio)
        try c.encode(onboardingComplete, forKey: .onboardingComplete)
        try c.encode(vocabulary, forKey: .vocabulary)
        try c.encode(asrModel, forKey: .asrModel)
        try c.encode(appAwareFormatting, forKey: .appAwareFormatting)
        try c.encode(appStyleOverrides, forKey: .appStyleOverrides)
        try c.encode(livePreviewEnabled, forKey: .livePreviewEnabled)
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
