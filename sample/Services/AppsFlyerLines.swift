import AppsFlyerLib

/*
 AppsFlyer, iPhone SDK 7.
 Sources, read 28 December 2026:
 https://dev.appsflyer.com/hc/docs/integrate-ios-sdk-7
 Not confirmed: that isStopped stops an iPhone app that has started, and whether version 7
 remembers it between launches. These lines don't rely on either.
 */
final class AppsFlyerLines {
    private let devKey: String
    private let appId: String
    private var started = false

    init(devKey: String, appId: String) {
        self.devKey = devKey
        self.appId = appId
    }

    func apply(marketing: Bool) {
        let appsFlyer = AppsFlyerLib.shared()
        if marketing {
            // Said on every launch: version 7 does not keep it between launches.
            appsFlyer.setConsentData(consent(true))
            appsFlyer.isStopped = false
            if started {
                appsFlyer.start()
            } else {
                started = true
                appsFlyer.initialize(devKey: devKey, appId: appId)
                appsFlyer.registerSessionReadyListener { AppsFlyerLib.shared().start() }
            }
        } else if started {
            appsFlyer.setConsentData(consent(false))
            appsFlyer.isStopped = true
        }
    }

    private func consent(_ yes: Bool) -> AppsFlyerConsent {
        AppsFlyerConsent(
            isUserSubjectToGDPR: true, hasConsentForDataUsage: NSNumber(value: yes),
            hasConsentForAdsPersonalization: NSNumber(value: yes),
            hasConsentForAdStorage: NSNumber(value: yes))
    }
}
