import AppKit
import SwiftUI

final class SoundShelfAppDelegate: NSObject, NSApplicationDelegate {
    private var menuController: StatusMenuController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        menuController = StatusMenuController()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

/// A native status button receives right-clicks even when the shelf is closed.
@MainActor
final class StatusMenuController: NSObject {
    private let model = MediaModel()
    private let macMute = MacMuteController()
    private let microphoneMute: MicrophoneMuteController
    private let shelfMute: ShelfMuteController
    private let restartController = AppRestartController()
    private let presentation = ShelfPresentation()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel = ShelfPanel()

    override init() {
        shelfMute = ShelfMuteController(model: model)
        microphoneMute = MicrophoneMuteController(model: model)
        super.init()
        if let button = statusItem.button {
            button.image = SoundShelfIcon.menuBar
            button.toolTip = "SoundShelf — click for controls; right-click for Theme, sound actions, and settings."
            button.setAccessibilityLabel("SoundShelf")
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        let content = ShelfView(
            model: model, shelfMute: shelfMute, macMute: macMute, microphoneMute: microphoneMute,
            presentation: presentation,
            restartApp: { [weak self] in self?.restart() },
            updateAppearance: { [weak self] theme in self?.panel.appearance = theme.appearance }
        )
        let host = ShelfHostingController(rootView: content)
        host.sizingOptions = [.preferredContentSize]
        host.resizePanel = { [weak panel] size in panel?.resize(to: size) }
        panel.contentViewController = host
    }

    @objc private func clicked() {
        guard let button = statusItem.button else { return }
        let event = NSApplication.shared.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            panel.orderOut(nil)
            makeMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button)
        } else if panel.isVisible {
            panel.orderOut(nil)
        } else {
            showPanel()
        }
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(item("Theme…", action: #selector(openTheme)))
        let showMic = item("Show Mic", action: #selector(toggleMicVisibility))
        showMic.state = UserDefaults.standard.bool(forKey: ShelfPresentation.micVisibilityKey) ? .on : .off
        menu.addItem(showMic)
        menu.addItem(.separator())
        let silenceShelf = item(shelfMute.menuTitle, action: #selector(toggleShelfSound))
        silenceShelf.isEnabled = shelfMute.canToggleFromMenu
        menu.addItem(silenceShelf)
        menu.addItem(item(macMute.menuTitle, action: #selector(toggleMacSound)))
        menu.addItem(.separator())
        let native = item("Connect Spotify & Music", action: #selector(toggleNative))
        native.state = model.nativeEnabled ? .on : .off
        menu.addItem(native)
        menu.addItem(item("Browser setup…", action: #selector(openGuide)))
        menu.addItem(.separator())
        let restart = item("Restart SoundShelf", action: #selector(restart))
        restart.isEnabled = !restartController.isRestarting
        menu.addItem(restart)
        menu.addItem(item("Quit SoundShelf", action: #selector(quit)))
        return menu
    }

    private func showPanel(appearance: Bool = false) {
        guard let button = statusItem.button else { return }
        presentation.showsAppearance = appearance
        let savedTheme = UserDefaults.standard.string(forKey: ShelfTheme.preferenceKey)
            .flatMap(ShelfTheme.init(rawValue:)) ?? .system
        panel.appearance = savedTheme.appearance
        panel.show(below: button)
    }

    private func item(_ title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func toggleNative() { model.nativeEnabled.toggle() }
    @objc private func openGuide() { model.openGuide() }
    @objc private func openTheme() {
        DispatchQueue.main.async { [weak self] in self?.showPanel(appearance: true) }
    }
    @objc private func toggleMicVisibility() {
        let defaults = UserDefaults.standard
        let key = ShelfPresentation.micVisibilityKey
        defaults.set(!defaults.bool(forKey: key), forKey: key)
        DispatchQueue.main.async { [weak self] in self?.showPanel() }
    }
    @objc private func toggleShelfSound() {
        if shelfMute.canToggleFromMenu { shelfMute.toggle() }
    }
    @objc private func toggleMacSound() {
        macMute.toggle()
        if macMute.error != nil {
            DispatchQueue.main.async { [weak self] in self?.showPanel() }
        }
    }
    @objc private func quit() { NSApplication.shared.terminate(nil) }
    @objc private func restart() {
        panel.orderOut(nil)
        restartController.restart(model: model, shelfMute: shelfMute, macMute: macMute)
    }
}
