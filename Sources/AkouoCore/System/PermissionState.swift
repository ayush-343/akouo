public enum Permission: Equatable { case granted, denied, notDetermined }

public struct PermissionState: Equatable {
    public var microphone: Permission
    public var accessibility: Permission
    public var tapActive: Bool

    public init(microphone: Permission, accessibility: Permission, tapActive: Bool) {
        self.microphone = microphone
        self.accessibility = accessibility
        self.tapActive = tapActive
    }

    public var needsOnboarding: Bool {
        microphone != .granted || accessibility != .granted || !tapActive
    }
}
