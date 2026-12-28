#if canImport(UIKit)
import ConsentKitCore
import SafariServices
import SwiftUI
import UIKit

/// What a screen shows now.
final class ScreenModel: ObservableObject {
    @Published var banner: Banner?
    @Published var choices: ChoicesWindow?
    /// The switches as the person has them.
    @Published var switches: [Purpose: Bool] = [:]
    /// The phone's text size, which the card follows.
    @Published var traits = UIScreen.main.traitCollection
    var granted = Choices.none
    /// Where the card is, in the window: touches elsewhere go to the app.
    var cardFrame = CGRect.zero
}

/// What a press on a screen does.
protocol Press: AnyObject {
    func choose(_ drawn: Drawn, _ action: String, custom: Choices?, press: String?)
    func openChoices(marketingFirst: Bool)
    func close()
    func openLink(_ url: String)
}

/// Lies over the app. It takes the touches on the card only, or all of them while the choices are
/// open.
final class OverlayWindow: UIWindow {
    var takesAll = false
    weak var model: ScreenModel?

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        takesAll || (model?.cardFrame.contains(point) ?? false)
    }
}

private final class Hosting: UIHostingController<RootView> {
    weak var appWindow: UIWindow?

    override var preferredStatusBarStyle: UIStatusBarStyle {
        appWindow?.rootViewController?.preferredStatusBarStyle ?? .default
    }
}

/// Tells when the page with a policy was closed. Apart from `Screens`, so that the system's
/// delegate protocol, which belongs to the main thread, doesn't pass that on to it.
private final class PageClosed: NSObject, SFSafariViewControllerDelegate {
    var closed: () -> Void = {}

    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        closed()
    }
}

/// Where our screens stand: the banner over the foot of the app without stopping it, and the
/// choices over all of it until closed.
final class Screens: Presenter, Press {
    private let engine: Engine
    let model = ScreenModel()
    private(set) var window: OverlayWindow?
    private weak var appWindow: UIWindow?
    private var observers: [NSObjectProtocol] = []
    private let page = PageClosed()

    init(engine: Engine) {
        self.engine = engine
        page.closed = { [weak self] in self?.pageClosed() }
        let center = NotificationCenter.default
        // The app came to the front: ask again if due, send what waits, show what waited.
        for name in [UIApplication.didBecomeActiveNotification, UIScene.didActivateNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] _ in
                self?.reattach(leaving: nil)
                self?.engine.foreground()
            })
        }
        observers.append(center.addObserver(
            forName: UIScene.didDisconnectNotification, object: nil, queue: .main
        ) { [weak self] note in
            self?.reattach(leaving: note.object as? UIScene)
        })
        observers.append(center.addObserver(
            forName: UIContentSizeCategory.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.model.traits = UIScreen.main.traitCollection
        })
    }

    func stop() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        model.banner = nil
        model.choices = nil
        removeWindow()
    }

    // MARK: - Presenter

    var isShowing: Bool { model.banner != nil || model.choices != nil }

    func show(_ banner: Banner) -> Bool {
        guard overlay() != nil else { return false }
        model.banner = banner
        announce(.layoutChanged)
        return true
    }

    func show(_ choices: ChoicesWindow) {
        // A window whose scene went away is replaced first, or the row would do nothing.
        reattach(leaving: nil)
        guard model.choices == nil, let window = overlay() else { return }
        model.granted = engine.granted
        model.switches = Dictionary(uniqueKeysWithValues: choices.purposes.map {
            ($0.purpose, $0.checked)
        })
        model.choices = choices
        cover(window)
        announce(.screenChanged)
    }

    // MARK: - Press

    func choose(_ drawn: Drawn, _ action: String, custom: Choices?, press: String?) {
        model.banner = nil
        model.choices = nil
        removeWindow()
        engine.choose(drawn, action, custom: custom, press: press)
    }

    func openChoices(marketingFirst: Bool) {
        engine.openChoices(self, marketingFirst: marketingFirst)
    }

    func close() {
        model.choices = nil
        window?.takesAll = false
        window?.accessibilityViewIsModal = false
        appWindow?.makeKey()
        if model.banner == nil { removeWindow() } else { announce(.layoutChanged) }
    }

    func openLink(_ url: String) {
        guard let address = URL(string: url), address.scheme?.lowercased() == "https",
              let window = window
        else { return }
        let safari = SFSafariViewController(url: address)
        safari.modalPresentationStyle = .fullScreen
        safari.delegate = page
        window.takesAll = true
        window.makeKey()
        window.rootViewController?.present(safari, animated: true)
    }

    private func pageClosed() {
        window?.takesAll = model.choices != nil
        if model.choices == nil { appWindow?.makeKey() }
    }

    // MARK: - The window

    /// The window takes every touch, and a screen reader stays in it.
    private func cover(_ window: OverlayWindow) {
        window.takesAll = true
        window.accessibilityViewIsModal = true
        window.makeKey()
    }

    /// A window stays with the scene it was made in. When that scene goes, what was on it moves
    /// to one that is there.
    private func reattach(leaving: UIScene?) {
        guard let old = window else {
            if isShowing, let next = overlay(), model.choices != nil { cover(next) }
            return
        }
        let lost: Bool
        if let scene = old.windowScene {
            lost = scene === leaving || scene.activationState == .unattached
        } else {
            // Made before the app had a scene.
            lost = UIApplication.shared.connectedScenes.contains { $0 is UIWindowScene }
        }
        guard lost else { return }
        removeWindow()
        if isShowing, let next = overlay(leaving: leaving), model.choices != nil { cover(next) }
    }

    private func overlay(leaving: UIScene? = nil) -> OverlayWindow? {
        if let window = window { return window }
        if UIApplication.shared.applicationState == .background { return nil }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0 !== leaving }
        let scene = scenes.first { $0.activationState == .foregroundActive }
            ?? scenes.first { $0.activationState == .foregroundInactive }
        let next: OverlayWindow
        let app: UIWindow?
        if let scene = scene {
            app = scene.windows.first { $0.isKeyWindow } ?? scene.windows.first
            next = OverlayWindow(windowScene: scene)
        } else if scenes.isEmpty {
            app = UIApplication.shared.delegate?.window ?? nil
            next = OverlayWindow(frame: UIScreen.main.bounds)
        } else {
            return nil
        }
        appWindow = app
        next.model = model
        next.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 1)
        next.backgroundColor = .clear
        // A dark or light look the app set for itself is followed; otherwise the phone's.
        let own = app?.overrideUserInterfaceStyle ?? .unspecified
        next.overrideUserInterfaceStyle = own != .unspecified
            ? own : app?.rootViewController?.overrideUserInterfaceStyle ?? .unspecified
        let hosting = Hosting(rootView: RootView(model: model, press: self))
        hosting.appWindow = app
        hosting.view.backgroundColor = .clear
        next.rootViewController = hosting
        model.traits = UIScreen.main.traitCollection
        next.isHidden = false
        window = next
        return next
    }

    private func removeWindow() {
        guard let gone = window else { return }
        window = nil
        let wasKey = gone.isKeyWindow
        gone.rootViewController?.presentedViewController?.dismiss(animated: false)
        gone.isHidden = true
        model.cardFrame = .zero
        if wasKey { appWindow?.makeKey() }
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }

    /// Says that a card appeared; the screen reader starts at its first element, the title.
    private func announce(_ notification: UIAccessibility.Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let view = self?.window?.rootViewController?.view else { return }
            UIAccessibility.post(notification: notification, argument: view)
        }
    }
}
#endif
