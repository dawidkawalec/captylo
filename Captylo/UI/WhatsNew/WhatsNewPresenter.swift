import AppKit
import SwiftUI

/// Opens the "Nowość" window (`WhatsNewView`) once after an update. A plain titled window, so
/// closing it lets `WindowPresenter` put the Dock policy back.
@MainActor
enum WhatsNewPresenter {
    static let windowSize = NSSize(width: 540, height: 520)
    static let windowStyle: NSWindow.StyleMask = [.titled, .closable, .fullSizeContentView]
    private static let windowIdentifier = "whats-new"

    private static var window: NSWindow?

    /// Normal GUI launch. Everything there is to announce counts as seen right away: a new user
    /// meets the feature in Ustawienia, and nobody sees the window twice.
    static func showIfNeeded(_ appState: AppState) {
        let settings = appState.settings
        let shows = WhatsNew.shouldShow(settings)
        WhatsNew.markSeen(settings)
        guard shows else { return }
        show(appState)
    }

    private static func show(_ appState: AppState) {
        let app = NSApplication.shared
        // Policy first, then activate (gotcha 61): an accessory app cannot become frontmost.
        if app.activationPolicy() != .regular {
            app.setActivationPolicy(.regular)
        }
        app.activate()

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: windowSize),
            styleMask: windowStyle,
            backing: .buffered,
            defer: false
        )
        configure(window, rootView: WhatsNewView(
            settings: appState.settings,
            openSettings: {
                close()
                appState.windowPresenter.openSettings()
            },
            close: close
        ))
        self.window = window
        window.makeKeyAndOrderFront(nil)
        // SwiftUI opens the main window shortly after launch and would cover this one.
        Task { @MainActor in
            for delay in [200, 600] {
                try? await Task.sleep(for: .milliseconds(delay))
                guard let window = self.window, window.isVisible, !window.isKeyWindow else { continue }
                window.makeKeyAndOrderFront(nil)
            }
        }
        Log.ui.info("What's new shown: \(WhatsNew.current, privacy: .public)")
    }

    /// Hosts the view in `window` (created with `windowStyle`). Also used by the design preview.
    static func configure(_ window: NSWindow, rootView: WhatsNewView) {
        let hosting = NSHostingController(rootView: rootView)
        // The root view has a fixed frame; never let SwiftUI resize the window.
        hosting.sizingOptions = []

        window.title = String(localized: "Nowość w Captylo")
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        // Must stay false, see `OnboardingPresenter.configure`.
        window.isMovableByWindowBackground = false
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.fullScreenNone]
        window.identifier = NSUserInterfaceItemIdentifier(windowIdentifier)
        window.contentViewController = hosting
        window.setContentSize(windowSize)
        window.center()
    }

    private static func close() {
        window?.close()
        window = nil
    }
}
