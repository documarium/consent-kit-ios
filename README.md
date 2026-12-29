# Privacy choices banner for iPhone

An **early version**. It has been tested on simulated phones only: no real phone, and nobody has
listened to it with a screen reader. Version `0.1.1` is the current one. The iPhone kit works the
same as in `0.1.0`.

A native screen that asks your app's users what they allow, drawn from the settings on your Apps page
in Documarium. iOS 15 and later, iPhone and iPad. No web view, no other library, no device ID.

## Add it

In Xcode: **File, Add Package Dependencies**, the address of this repository, and the version
`0.1.1`. Add the `ConsentKit` library to your app.

A `consent-start.json` file in your app's target is what a first launch without a connection shows.
Download it on your Apps page, under *For your developer*, and again before each release of your
app. Without it, such a launch shows nothing and allows nothing.

## Use it

```swift
import ConsentKit

// In application(_:didFinishLaunchingWithOptions:), before anything optional.
ConsentKit.start(appKey: "your app key")

// When your first screen is up.
ConsentKit.showIfNeeded()

// Before anything optional, and again whenever it changes.
ConsentKit.onChange { allowed in
    if allowed.contains(.analytics) { /* start analytics */ }
}

// A "Privacy choices" row in your settings.
ConsentKit.openChoices()

// Apple's tracking question, asked only after a yes to marketing.
ConsentKit.askAppleTracking()
```

`ConsentKit.isAllowed(purpose)` answers from any thread. **Anything not known is a no.** Where the
law asks only for a notice for a purpose (all of them in the United States, some in Switzerland and
Canada), that purpose is allowed until the person says no; otherwise it is not allowed until a yes. The kit
cannot stop a service your app starts anyway: your code has to wait for the yes. For Apple's question,
add `NSUserTrackingUsageDescription` to `Info.plist`.

`ConsentKit.onChange` keeps your listener for as long as the app runs. A screen that goes away keeps
what it returns and calls `remove()`.

## Services that start by themselves

Firebase Analytics, Crashlytics and Meta can start collecting before anyone answers unless your
`Info.plist` says not to. In a debug build the kit stops at `start` and names the missing entry; a
release build only writes it to the log. It cannot see whether your code waits for the yes.

## Lines for each service

The [sample app](sample/Services) has the lines for AppsFlyer 7, Firebase, Meta and Adjust, each with
the service's own page it was read from and the date, and the `Info.plist` entries are in
[sample/project.yml](sample/project.yml). **Nobody has run them in a customer's app.**

Take out the lines that start these services in your app today, or they run before the answer. Take
out your own call to Apple's tracking question too: it belongs after our screen. If your app calls
`FirebaseApp.configure()` itself, keep it above `ReadyLines.install()` or take it out, because a
second call crashes. Facebook Login needs Meta's SDK started, and these lines start it only after a
yes to marketing and a yes to Apple's question.

## A banner you are trying

A banner that is being tried shows only in a debug build, under the strictest rule, and its records
are marked as trial records.

## What it keeps and sends

- Keeps, in one file in your app's support folder, left out of backups: the settings it last read,
  the choice made, and choices still waiting to be sent. A new phone asks again.
- Asks `consent.documarium.com` for your banner's settings.
- Sends each choice: what was chosen, when, the language, the versions, "iPhone", whether the build
  is a debug build, your app's version, and a random consent ID made at the first choice. The server
  notes the country and region the choice came from. It does not store the IP address.

The kit carries its own privacy manifest. For Apple's privacy labels, our reading is: *Identifiers,
Device ID* (the random consent ID) and *Location, Coarse Location*, both for *App Functionality*, not
used for tracking. Say linked if your app connects them to a person, or if the law that applies to
you counts them as personal data. The kit's own privacy manifest says not linked. **We drafted this;
no lawyer has reviewed it. Check it against your own app.**

## What it is not for

Apps that show personalised Google ads (Google takes the answer for those only from a tool it has
certified, and this is not one), apps made for children, TVs, watches and game engines. Flutter and
React Native are not supported yet.

## Support

hello@documarium.com. Security reports: see [SECURITY.md](SECURITY.md).

## Build and test

`swift test` runs the rules and behaviour, on a Mac or Linux. The sample apps and screen tests need
Xcode: `cd sample && xcodegen generate`, then open `ConsentSample.xcodeproj`. No release can be built
while the words or looks still await approval.

## Licence

Apache-2.0, see [LICENSE](LICENSE) and [NOTICE](NOTICE). The Documarium name and logo are not part of
that licence.
