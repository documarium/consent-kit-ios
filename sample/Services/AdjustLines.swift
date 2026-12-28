import AdjustSdk

/*
 Adjust, iOS SDK 5.
 Sources, read 28 December 2026:
 https://dev.adjust.com/en/sdk/ios/
 https://dev.adjust.com/en/sdk/ios/features/privacy
 */
final class AdjustLines {
    private let token: String
    private var started = false

    init(token: String) {
        self.token = token
    }

    func apply(marketing: Bool) {
        if marketing {
            if !started {
                started = true
                Adjust.initSdk(ADJConfig(appToken: token, environment: ADJEnvironmentProduction))
            }
            // Also on the first start: a no from an earlier launch may be remembered.
            Adjust.enable()
            Adjust.trackMeasurementConsent(true)
        } else if started {
            Adjust.trackMeasurementConsent(false)
            Adjust.disable()
        }
    }
}
