import FacebookCore
import UIKit

/*
 Meta's SDK for iPhone, facebook-ios-sdk 18.
 Sources, read 28 December 2026:
 https://developers.facebook.com/documentation/app-events/getting-started-app-events-ios
 https://developers.facebook.com/docs/app-events/gdpr-compliance
 Don't call ApplicationDelegate at launch: call it only after a yes, as below.
 */
final class MetaLines {
    private var started = false

    func apply(marketing: Bool) {
        Settings.shared.isAutoLogAppEventsEnabled = marketing
        Settings.shared.isAdvertiserIDCollectionEnabled = marketing
        if marketing && !started {
            started = true
            _ = ApplicationDelegate.shared.application(
                UIApplication.shared, didFinishLaunchingWithOptions: nil)
        }
    }
}
