import FirebaseAnalytics
import FirebaseCore
import FirebaseCrashlytics
import Foundation

/*
 Firebase Analytics and Crashlytics, firebase-ios-sdk 13.
 Sources, read 28 December 2026:
 https://firebase.google.com/docs/analytics/ios/configure-data-collection
 https://developers.google.com/tag-platform/security/guides/app-consent
 https://firebase.google.com/docs/crashlytics/ios/customize-crash-reports
 The Info.plist entries are in project.yml.
 If your app calls FirebaseApp.configure() itself, keep that call above ReadyLines.install() or take
 it out: a second call crashes.
 */
final class FirebaseLines {
    private var configured: Bool {
        if FirebaseApp.app() != nil { return true }
        // Without your GoogleService-Info.plist there is nothing to start.
        guard Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil
        else { return false }
        FirebaseApp.configure()
        return true
    }

    func apply(analytics: Bool, marketing: Bool) {
        guard configured else { return }
        let measuring: ConsentStatus = analytics ? .granted : .denied
        let advertising: ConsentStatus = marketing ? .granted : .denied
        Analytics.setConsent([
            .analyticsStorage: measuring,
            .adStorage: advertising,
            .adUserData: advertising,
            .adPersonalization: advertising,
        ])
        Analytics.setAnalyticsCollectionEnabled(analytics)
        Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(analytics)
    }
}
