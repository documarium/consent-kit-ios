#if canImport(UIKit)
import AppTrackingTransparency
import ConsentKitCore
import UIKit

/// What a person can allow.
public typealias Purpose = ConsentKitCore.Purpose

/// The privacy choices banner in your app.
///
///     ConsentKit.start(appKey: "your app key")           // once, at launch
///     ConsentKit.showIfNeeded()                          // when your first screen is up
///     if ConsentKit.isAllowed(.analytics) { ... }        // before anything optional starts
///     ConsentKit.onChange { allowed in ... }             // and after every change
///     ConsentKit.openChoices()                           // from a "Privacy choices" row
///
/// Nothing optional is allowed until a person says yes, except where the law asks only for a
/// notice for that purpose (all of them in the United States, some in Switzerland and Canada):
/// there it is allowed until a person says no. Whenever the kit cannot tell, the answer is no.
/// Call everything but `isAllowed` on the main thread; from elsewhere the call moves there.
public enum ConsentKit {
    /// This release of the kit.
    public static let version = "0.1.1"

    static let base = "https://consent.documarium.com"

    private static let lock = NSLock()
    private static var engine: Engine?
    private static var screens: Screens?
    private static var warned = false
    private static var pending: [Listening] = []

    /// What `onChange` returns. The kit keeps the listener until `remove` is called.
    public final class Subscription {
        private let listening: Listening

        fileprivate init(_ listening: Listening) {
            self.listening = listening
        }

        /// The listener is not called again.
        public func remove() {
            ConsentKit.onMain {
                self.listening.stop()
                ConsentKit.pending.removeAll { $0 === self.listening }
            }
        }
    }

    /// What asks Apple's question; a test puts its own here.
    static var askApple: (@escaping (Bool) -> Void) -> Void = { done in
        if ATTrackingManager.trackingAuthorizationStatus != .notDetermined {
            done(ATTrackingManager.trackingAuthorizationStatus == .authorized)
            return
        }
        // Apple shows its question only to an app in front. Asked while the app is still opening,
        // nothing is shown, so it waits for that.
        whenActive {
            // Looked at again: the yes may have gone while the app was coming to the front.
            guard running?.mayAskTracking == true else {
                done(false)
                return
            }
            ATTrackingManager.requestTrackingAuthorization { status in
                DispatchQueue.main.async { done(status == .authorized) }
            }
        }
    }

    private static func whenActive(_ ask: @escaping () -> Void) {
        if UIApplication.shared.applicationState == .active {
            ask()
            return
        }
        var waiting: NSObjectProtocol?
        waiting = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            guard let observer = waiting else { return }
            waiting = nil
            NotificationCenter.default.removeObserver(observer)
            ask()
        }
    }

    private static var running: Engine? {
        lock.lock()
        defer { lock.unlock() }
        return engine
    }

    /// Starts the kit with the app key from your Apps page. Calling it again does nothing.
    public static func start(appKey: String) {
        start(appKey: appKey, base: base, folder: PhoneHost.standardFolder, bundle: .main)
    }

    static func start(appKey: String, base: String, folder: URL, bundle: Bundle) {
        onMain {
            if running != nil { return }
            let host = PhoneHost(base: base, folder: folder, bundle: bundle)
            guard Engine.isAppKey(appKey) else {
                host.log("That is not an app key. Copy it from your Apps page.")
                return
            }
            if host.trialCopy { checkServices(bundle) } else {
                for problem in serviceProblems(bundle) { host.log(problem) }
            }
            guard let parity = Kit.resource("consentkit_parity").flatMap({ Parity($0) }),
                  let words = Kit.resource("consentkit_words"),
                  let engine = Engine(host: host, parity: parity, appWords: words, appKey: appKey,
                                      kitVersion: version, parityHash: Look.parityHash,
                                      platform: "ios")
            else {
                host.log("The kit's own files are missing from the app.")
                return
            }
            let screens = Screens(engine: engine)
            lock.lock()
            self.engine = engine
            self.screens = screens
            let waiting = pending
            pending = []
            lock.unlock()
            engine.start()
            for listening in waiting { engine.onChange(listening) }
        }
    }

    /// Shows the banner over your app if a question is due, else nothing.
    public static func showIfNeeded() {
        onMain {
            guard let engine = started(), let screens = screens else { return }
            engine.showIfNeeded(screens)
        }
    }

    /// Whether this purpose may run now. Safe to call from any thread.
    public static func isAllowed(_ purpose: Purpose) -> Bool {
        guard let engine = running else {
            if !warned {
                warned = true
                NSLog("ConsentKit: isAllowed was called before start: the answer is no.")
            }
            return false
        }
        return engine.isAllowed(purpose)
    }

    /// Calls the listener on the main thread now and after every change. A screen that goes away
    /// keeps what this returns and calls `remove`.
    @discardableResult
    public static func onChange(_ listener: @escaping (Set<Purpose>) -> Void) -> Subscription {
        let listening = Listening(listener)
        onMain {
            if let engine = running {
                engine.onChange(listening)
            } else {
                pending.append(listening)
            }
        }
        return Subscription(listening)
    }

    /// Opens the choices window, for a "Privacy choices" row in your settings.
    public static func openChoices() {
        onMain {
            guard let engine = started(), let screens = screens else { return }
            engine.openChoices(screens)
        }
    }

    /// Asks Apple's tracking question, only after a yes to marketing. Never before the person has
    /// pressed a button, even where marketing is allowed by a notice alone, and never after a no:
    /// then it answers `false` at once and Apple's question is not shown. Needs
    /// `NSUserTrackingUsageDescription` in `Info.plist`.
    public static func askAppleTracking(_ done: ((Bool) -> Void)? = nil) {
        onMain {
            guard running?.mayAskTracking == true else {
                done?(false)
                return
            }
            if Bundle.main.object(forInfoDictionaryKey: "NSUserTrackingUsageDescription") == nil {
                NSLog("ConsentKit: add NSUserTrackingUsageDescription to Info.plist first.")
                done?(false)
                return
            }
            askApple { done?($0) }
        }
    }

    private static func started() -> Engine? {
        if let engine = running { return engine }
        NSLog("ConsentKit: call ConsentKit.start first.")
        return nil
    }

    private static func serviceProblems(_ bundle: Bundle) -> [String] {
        TrialCheck.problems(isInApp: { NSClassFromString($0) != nil },
                            info: bundle.infoDictionary ?? [:])
    }

    /// A trial copy stops at once while a service would start before the banner was answered.
    private static func checkServices(_ bundle: Bundle) {
        let problems = serviceProblems(bundle)
        if !problems.isEmpty {
            fatalError("ConsentKit: " + problems.joined(separator: " "))
        }
    }

    private static func onMain(_ run: @escaping () -> Void) {
        if Thread.isMainThread { run() } else { DispatchQueue.main.async(execute: run) }
    }

    /// For tests: forgets the running kit.
    static func reset() {
        screens?.stop()
        lock.lock()
        screens = nil
        engine = nil
        pending = []
        lock.unlock()
        warned = false
    }

    static var currentScreens: Screens? { screens }
}
#endif
