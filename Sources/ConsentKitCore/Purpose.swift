/// What a person can allow. What the app needs to run is not asked about.
public enum Purpose: String, CaseIterable, Sendable {
    case functional, analytics, marketing

    /// The name the settings and the records use.
    public var key: String { rawValue }
}
