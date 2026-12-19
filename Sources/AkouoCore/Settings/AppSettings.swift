import Foundation

public enum CleanupModelTier: String, CaseIterable, Codable, Sendable {
    /// Lightweight Qwen3-0.6B (~610 MB, fastest, ~180 ms on M3).
    case fast
    /// Pro Qwen3-1.7B (~1.1 GB, best Cleanup + App-Aware Tone).
    case pro

    public var displayName: String {
        switch self {
        case .fast: "Fast — 0.6B (≈ 610 MB)"
        case .pro: "Pro — 1.7B Smart Formatting (≈ 1.1 GB)"
        }
    }

    public var manifestFilename: String {
        switch self {
        case .fast: "manifest.json"
        case .pro: "manifest-pro.json"
        }
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var trigger: TriggerKey = .fn
    public var voiceEditBetaEnabled = false
    public var voiceEditTrigger: TriggerKey? = .rightOption
    public var micDeviceUID: String? = nil
    public var launchAtLogin = false
    public var cleanupEnabled = true
    public var cleanupModelTier: CleanupModelTier = .fast
    public var keepAudio = false
    public var onboardingComplete = false
    public var vocabulary: [VocabularyEntry] = []
    public var asrModel: ASRModelChoice = .parakeetV2
    public var appAwareFormatting = true
    public var appStyleOverrides: [String: AppFormattingStyle] = [:]
    public var categoryStyles: [AppCategory: ToneStyle] = [:]
    public var categoryAIPolish: [AppCategory: Bool] = [:]
    public var livePreviewEnabled = true
    public var hapticFeedbackEnabled = true
    public var hapticIntensity: Double = 0.7

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case trigger, voiceEditBetaEnabled, voiceEditTrigger, micDeviceUID, launchAtLogin, cleanupEnabled, cleanupModelTier
        case keepAudio, onboardingComplete, vocabulary, asrModel
        case appAwareFormatting, appStyleOverrides, categoryStyles, categoryAIPolish, livePreviewEnabled, hapticFeedbackEnabled, hapticIntensity
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        trigger = try c.decodeIfPresent(TriggerKey.self, forKey: .trigger) ?? .fn
        voiceEditBetaEnabled = try c.decodeIfPresent(Bool.self, forKey: .voiceEditBetaEnabled) ?? false
        if c.contains(.voiceEditTrigger) {
            voiceEditTrigger = try c.decodeIfPresent(TriggerKey.self, forKey: .voiceEditTrigger)
        } else {
            voiceEditTrigger = trigger == .rightOption ? nil : .rightOption
        }
        micDeviceUID = try c.decodeIfPresent(String.self, forKey: .micDeviceUID)
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        cleanupEnabled = try c.decodeIfPresent(Bool.self, forKey: .cleanupEnabled) ?? true
        cleanupModelTier = try c.decodeIfPresent(CleanupModelTier.self, forKey: .cleanupModelTier) ?? .fast
        keepAudio = try c.decodeIfPresent(Bool.self, forKey: .keepAudio) ?? false
        onboardingComplete = try c.decodeIfPresent(Bool.self, forKey: .onboardingComplete) ?? false
        vocabulary = try c.decodeIfPresent([VocabularyEntry].self, forKey: .vocabulary) ?? []
        asrModel = try c.decodeIfPresent(ASRModelChoice.self, forKey: .asrModel) ?? .parakeetV2
        appAwareFormatting = try c.decodeIfPresent(Bool.self, forKey: .appAwareFormatting) ?? true
        appStyleOverrides = try c.decodeIfPresent([String: AppFormattingStyle].self, forKey: .appStyleOverrides) ?? [:]
        categoryStyles = try c.decodeIfPresent([AppCategory: ToneStyle].self, forKey: .categoryStyles) ?? [:]
        categoryAIPolish = try c.decodeIfPresent([AppCategory: Bool].self, forKey: .categoryAIPolish) ?? [:]
        livePreviewEnabled = try c.decodeIfPresent(Bool.self, forKey: .livePreviewEnabled) ?? true
        hapticFeedbackEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticFeedbackEnabled) ?? true
        hapticIntensity = min(1.0, max(0.2, try c.decodeIfPresent(Double.self, forKey: .hapticIntensity) ?? 0.7))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(trigger, forKey: .trigger)
        try c.encode(voiceEditBetaEnabled, forKey: .voiceEditBetaEnabled)
        try c.encode(voiceEditTrigger, forKey: .voiceEditTrigger)
        try c.encodeIfPresent(micDeviceUID, forKey: .micDeviceUID)
        try c.encode(launchAtLogin, forKey: .launchAtLogin)
        try c.encode(cleanupEnabled, forKey: .cleanupEnabled)
        try c.encode(cleanupModelTier, forKey: .cleanupModelTier)
        try c.encode(keepAudio, forKey: .keepAudio)
        try c.encode(onboardingComplete, forKey: .onboardingComplete)
        try c.encode(vocabulary, forKey: .vocabulary)
        try c.encode(asrModel, forKey: .asrModel)
        try c.encode(appAwareFormatting, forKey: .appAwareFormatting)
        try c.encode(appStyleOverrides, forKey: .appStyleOverrides)
        try c.encode(categoryStyles, forKey: .categoryStyles)
        try c.encode(categoryAIPolish, forKey: .categoryAIPolish)
        try c.encode(livePreviewEnabled, forKey: .livePreviewEnabled)
        try c.encode(hapticFeedbackEnabled, forKey: .hapticFeedbackEnabled)
        try c.encode(hapticIntensity, forKey: .hapticIntensity)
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
