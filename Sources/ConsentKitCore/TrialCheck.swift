/// The services that start by themselves unless `Info.plist` says not to.
public enum TrialCheck {
    struct Service {
        let name: String
        /// A class that is in the app when the service is.
        let marker: String
        let flag: String
    }

    static let services = [
        Service(name: "Firebase Analytics", marker: "FIRAnalytics",
                flag: "FIREBASE_ANALYTICS_COLLECTION_ENABLED"),
        Service(name: "Crashlytics", marker: "FIRCrashlytics",
                flag: "FirebaseCrashlyticsCollectionEnabled"),
        Service(name: "Meta", marker: "FBSDKSettings", flag: "FacebookAutoLogAppEventsEnabled"),
        Service(name: "Meta", marker: "FBSDKSettings",
                flag: "FacebookAdvertiserIDCollectionEnabled"),
    ]

    /// One sentence for each service that would start before the banner was answered.
    public static func problems(isInApp: (String) -> Bool, info: [String: Any]) -> [String] {
        services.compactMap { service in
            if !isInApp(service.marker) { return nil }
            if let value = info[service.flag] as? Bool, !value { return nil }
            return "\(service.name) starts by itself. Add \(service.flag) to Info.plist as a "
                + "Boolean set to NO."
        }
    }
}
