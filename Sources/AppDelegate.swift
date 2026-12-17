import Cocoa
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let overlayController = NotchOverlayController()
    private var statusItem: NSStatusItem!

    private var activeMenuItem: NSMenuItem!
    private var roundedCornersMenuItem: NSMenuItem!
    private var cornerSizeMenuItems: [NSMenuItem] = []
    private var launchAtLoginMenuItem: NSMenuItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        Preferences.registerDefaults()
        setupStatusBar()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersDidChange(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(screenParametersDidChange(_:)), name: name, object: nil
            )
        }

        overlayController.update()
        // Oturum açılışında masaüstü ve menü çubuğu daha geç hazır olabilir.
        for delay in [0.5, 2.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.overlayController.update()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if Preferences.hideMenuBarIcon || !statusItem.isVisible {
            Preferences.hideMenuBarIcon = false
            statusItem.isVisible = true
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        overlayController.tearDownAll()
    }

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            let symbol = NSImage(
                systemSymbolName: "menubar.rectangle",
                accessibilityDescription: "Örtgeç"
            ) ?? NSImage(
                systemSymbolName: "rectangle.topthird.inset.filled",
                accessibilityDescription: "Örtgeç"
            )
            symbol?.isTemplate = true
            button.image = symbol
            button.toolTip = "Örtgeç"
            button.appearsDisabled = !Preferences.isEnabled
        }

        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false

        activeMenuItem = NSMenuItem(
            title: "Aktif",
            action: #selector(toggleActive(_:)),
            keyEquivalent: ""
        )
        activeMenuItem.target = self
        menu.addItem(activeMenuItem)

        roundedCornersMenuItem = NSMenuItem(
            title: "Oval Köşeler",
            action: #selector(toggleRoundedCorners(_:)),
            keyEquivalent: ""
        )
        roundedCornersMenuItem.target = self
        menu.addItem(roundedCornersMenuItem)

        let cornerSizeParentItem = NSMenuItem(
            title: "Köşe Boyutu",
            action: nil,
            keyEquivalent: ""
        )
        let cornerSizeSubmenu = NSMenu(title: "Köşe Boyutu")
        cornerSizeSubmenu.autoenablesItems = false

        cornerSizeMenuItems.removeAll()
        for size in CornerSize.allCases {
            let item = NSMenuItem(
                title: size.title,
                action: #selector(selectCornerSize(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.tag = size.rawValue
            cornerSizeSubmenu.addItem(item)
            cornerSizeMenuItems.append(item)
        }
        cornerSizeParentItem.submenu = cornerSizeSubmenu
        menu.addItem(cornerSizeParentItem)

        menu.addItem(.separator())

        launchAtLoginMenuItem = NSMenuItem(
            title: "Mac Başlatıldığında Aç",
            action: #selector(toggleLaunchAtLogin(_:)),
            keyEquivalent: ""
        )
        launchAtLoginMenuItem.target = self
        menu.addItem(launchAtLoginMenuItem)

        let hideIconItem = NSMenuItem(
            title: "Menü Çubuğu İkonunu Gizle",
            action: #selector(hideMenuBarIcon(_:)),
            keyEquivalent: ""
        )
        hideIconItem.target = self
        menu.addItem(hideIconItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Çıkış",
            action: #selector(quitApp(_:)),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        updateMenuStates()
        statusItem.menu = menu
        statusItem.isVisible = !Preferences.hideMenuBarIcon
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        updateMenuStates()
    }

    private func updateMenuStates() {
        let isEnabled = Preferences.isEnabled
        let selectedSize = Preferences.cornerSize

        activeMenuItem.state = isEnabled ? .on : .off
        roundedCornersMenuItem.state = Preferences.roundedCornersEnabled ? .on : .off

        for item in cornerSizeMenuItems {
            item.state = (item.tag == selectedSize.rawValue) ? .on : .off
        }

        launchAtLoginMenuItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        statusItem.button?.appearsDisabled = !isEnabled
    }

    @objc private func screenParametersDidChange(_ notification: Notification) {
        overlayController.update()
    }

    @objc private func toggleActive(_ sender: NSMenuItem) {
        Preferences.isEnabled.toggle()
        updateMenuStates()
        overlayController.update()
    }

    @objc private func toggleRoundedCorners(_ sender: NSMenuItem) {
        Preferences.roundedCornersEnabled.toggle()
        updateMenuStates()
        overlayController.update()
    }

    @objc private func selectCornerSize(_ sender: NSMenuItem) {
        guard let size = CornerSize(rawValue: sender.tag) else { return }
        Preferences.cornerSize = size
        if !Preferences.roundedCornersEnabled {
            Preferences.roundedCornersEnabled = true
        }
        updateMenuStates()
        overlayController.update()
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            if service.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            } else {
                NSLog("Örtgeç: Başlangıç öğesi güncellenemedi: %@", error.localizedDescription)
            }
        }
        UserDefaults.standard.set(service.status == .enabled, forKey: "launchAtLogin")
        updateMenuStates()
    }

    @objc private func hideMenuBarIcon(_ sender: NSMenuItem) {
        Preferences.hideMenuBarIcon = true
        statusItem.isVisible = false

        if !Preferences.hasShownHideIconAlert {
            Preferences.hasShownHideIconAlert = true

            if #available(macOS 14.0, *) {
                NSApp.activate()
            } else {
                NSApp.activate(ignoringOtherApps: true)
            }

            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = "Menü Çubuğu İkonu Gizlendi"
            alert.informativeText = "İkon gizlendi. Tekrar göstermek için uygulamayı Spotlight veya Uygulamalar klasöründen yeniden açmanız yeterlidir."
            alert.addButton(withTitle: "Tamam")
            alert.runModal()
        }
    }

    @objc private func quitApp(_ sender: NSMenuItem) {
        NSApplication.shared.terminate(nil)
    }
}
