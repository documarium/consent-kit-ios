import ConsentKit

/// Every service waits for a yes. Nobody has run these lines in a customer's app: check them in
/// yours, and keep the Info.plist entries (see project.yml in this folder).
///
/// The advertising services also wait for Apple's tracking question, which comes after a yes to
/// marketing. A no there means no tracking, whatever was answered in the banner. So in the United
/// States, where a notice allows marketing at once, these services wait for a press on it.
enum ReadyLines {
    static func install() {
        let firebase = FirebaseLines()
        let meta = MetaLines()
        let appsFlyer = AppsFlyerLines(devKey: "your AppsFlyer key", appId: "your Apple app id")
        let adjust = AdjustLines(token: "your Adjust token")
        // Called now with what is allowed, and again after every change.
        ConsentKit.onChange { allowed in
            let analytics = allowed.contains(.analytics)
            // A new advertising service goes in here too, or it skips Apple's question.
            let advertising: (Bool) -> Void = { marketing in
                firebase.apply(analytics: ConsentKit.isAllowed(.analytics), marketing: marketing)
                meta.apply(marketing: marketing)
                appsFlyer.apply(marketing: marketing)
                adjust.apply(marketing: marketing)
            }
            firebase.apply(analytics: analytics, marketing: false)
            if allowed.contains(.marketing) {
                // Answers at once when Apple's question was answered before.
                ConsentKit.askAppleTracking { tracking in
                    advertising(tracking && ConsentKit.isAllowed(.marketing))
                }
            } else {
                advertising(false)
            }
        }
    }
}
