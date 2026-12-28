import Foundation

#if DEBUG
@testable import ConsentKit
#else
import ConsentKit
#endif

/// Lets the tests start from nothing and answer from their own address. Your app needs one line:
/// `ConsentKit.start(appKey:)`.
enum TestHooks {
    static func start(appKey: String) {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-consentReset") {
            try? FileManager.default.removeItem(at: PhoneHost.standardFolder)
        }
        // A launch argument, `-consentBase <address>`.
        if let base = UserDefaults.standard.string(forKey: "consentBase") {
            ConsentKit.start(appKey: appKey, base: base, folder: PhoneHost.standardFolder,
                             bundle: .main)
            return
        }
        #endif
        ConsentKit.start(appKey: appKey)
    }
}
