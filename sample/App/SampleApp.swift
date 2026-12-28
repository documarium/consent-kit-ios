import ConsentKit
import SwiftUI

/// Replace with the app key on your Apps page.
let appKey = "samplesample0000"

@main
struct SampleApp: App {
    @StateObject private var consent = Consent()

    var body: some Scene {
        WindowGroup {
            // The accessibility test asks for an empty screen behind the banner.
            if UserDefaults.standard.bool(forKey: "consentBlank") {
                // Reading `consent` makes it, and with it starts the kit.
                Color.white.ignoresSafeArea().accessibilityLabel(consent.allowed)
                    .accessibilityHidden(true)
                    .onAppear { ConsentKit.showIfNeeded() }
            } else {
                settings
            }
        }
    }

    private var settings: some View {
        NavigationView {
            List {
                Section("Allowed now") {
                    Text(consent.allowed).accessibilityIdentifier("allowed")
                }
                Section("Settings") {
                    // The row every app needs: a person can change their mind at any time.
                    Button("Privacy choices") { ConsentKit.openChoices() }
                        .accessibilityIdentifier("privacy-choices-row")
                }
            }
            .navigationTitle("Sample app")
        }
        .navigationViewStyle(.stack)
        .onAppear { ConsentKit.showIfNeeded() }
    }
}

final class Consent: ObservableObject {
    @Published var allowed = "nothing"

    init() {
        // Once, at launch.
        TestHooks.start(appKey: appKey)
        ConsentKit.onChange { [weak self] purposes in
            let names = purposes.map(\.key).sorted()
            self?.allowed = names.isEmpty ? "nothing" : names.joined(separator: ", ")
        }
        ReadyLines.install()
    }
}
