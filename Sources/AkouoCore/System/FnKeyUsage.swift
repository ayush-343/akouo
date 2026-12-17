public enum FnKeyUsage {
    /// `AppleFnUsageType` 0 is "Do Nothing"; anything else (or unset) makes Fn open the emoji picker or dictation.
    public static func needsChange(appleFnUsageType: Int?) -> Bool { appleFnUsageType != 0 }
}
