import AppKit
import mISOCore
import SwiftUI

/// Délégué principal : gestion fenêtre unique Socle, NSToolbar unifié vide, lancement centré,
/// mode silencieux (--silent / --capture), réception URL `miso://` et notifications FinderSync.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var mainWindow: NSWindow?
    private var isSilentLaunch = false
    private var captureDir: String?
    private var captureTheme: AppThemeChoice?
    private var captureTab: MainTab?
    private var captureSettings = false
    private var captureAbout = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        parseLaunchArguments()

        Socle.brand(Brand.name, color: Brand.color)
        let state = AppState.shared
        if let t = captureTheme { state.themeChoice = t }
        if let tab = captureTab { state.activeTab = tab }
        state.bootstrap()

        // Configuration de l'Updater commun
        UpdateEngine.shared.configure(repo: "mISO", lang: { L10n.lang }, brandName: Brand.name)
        UpdateEngine.shared.autoInstall = { AppState.shared.autoInstallUpdates }
        UpdateEngine.shared.canInstall = { !AppState.shared.isWorking }
        UpdateEngine.shared.start()

        // Services système macOS + Présence Dock / barre de menus
        NSApp.servicesProvider = PresenceController.shared
        NSUpdateDynamicServices()

        PresenceController.shared.onOpenMainWindow = { [weak self] in self?.showMainWindow(silent: false) }
        PresenceController.shared.onOpenCreate = { [weak self] in
            AppState.shared.activeTab = .create
            self?.showMainWindow(silent: false)
        }
        PresenceController.shared.onOpenConvert = { [weak self] in
            AppState.shared.activeTab = .convert
            self?.showMainWindow(silent: false)
        }
        PresenceController.shared.onOpenSettings = { SettingsWindowController.shared.show(silent: false) }

        if isSilentLaunch {
            NSApp.setActivationPolicy(.accessory)
        } else {
            PresenceController.shared.apply(mode: state.presenceMode, silent: false)
        }

        buildMainMenu()
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let step = InterfaceZoom.shortcut(event) else { return event }
            LookPrefs.shared.step(step)
            return nil
        }
        registerFinderSyncListener()

        if !isSilentLaunch || captureDir != nil {
            showMainWindow(silent: isSilentLaunch)
        }

        if let dir = captureDir {
            scheduleCaptureAndQuit(directory: dir)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow(silent: false)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        AppState.shared.presenceMode == .dockOnly
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            if url.scheme == "miso" {
                handleDeepLink(url)
            } else if url.isFileURL {
                AppState.shared.handleDroppedOrOpenedURLs([url], autoMount: true)
            }
        }
    }

    // MARK: - Fenêtre principale (Socle standard, NSToolbar unifié vide, centrée)

    func showMainWindow(silent: Bool) {
        if mainWindow == nil {
            let root = LookRoot {
                MainWindowView(state: AppState.shared) {
                    SettingsWindowController.shared.show(silent: silent)
                }
            }
            let look = LookPrefs.shared
            let zoom = CGFloat(look.zoom)
            WindowChrome.scale = zoom
            let size = NSSize(width: (LookPrefs.mainBase.width * zoom).rounded(), height: (LookPrefs.mainBase.height * zoom).rounded())
            let w = ZoomableWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            w.contentMinSize = NSSize(width: LookPrefs.mainMinimum.width * zoom, height: LookPrefs.mainMinimum.height * zoom)
            w.title = Brand.name
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.titlebarSeparatorStyle = .none
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.applyAppBackground()

            let hosting = NSHostingView(rootView: root)
            hosting.sizingOptions = []
            hosting.frame = NSRect(origin: .zero, size: size)
            hosting.autoresizingMask = [.width, .height]
            w.contentView = hosting
            w.setContentSize(size)
            WindowChrome.apply(w)
            look.window = w
            w.socleCenter()
            mainWindow = w
        }

        mainWindow?.applyAppBackground()
        mainWindow?.presentSocle(silent: silent)
        placeButtons()
    }

    private func placeButtons() {
        DispatchQueue.main.async { [weak self] in
            if let w = self?.mainWindow { WindowChrome.placeButtons(w) }
        }
    }

    func windowDidResize(_ notification: Notification) { replaceButtons(notification) }
    func windowDidBecomeKey(_ notification: Notification) { replaceButtons(notification) }
    func windowDidResignKey(_ notification: Notification) { replaceButtons(notification) }
    func windowDidExitFullScreen(_ notification: Notification) { replaceButtons(notification) }
    private func replaceButtons(_ n: Notification) {
        if let w = n.object as? NSWindow, w === mainWindow { WindowChrome.placeButtons(w) }
    }

    // MARK: - Liens internes `miso://` et notifications FinderSync

    private func registerFinderSyncListener() {
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleFinderSyncNotification(_:)),
            name: Notification.Name("fr.stephan.miso.finderAction"),
            object: nil
        )
    }

    @objc private func handleFinderSyncNotification(_ note: Notification) {
        guard let info = note.userInfo,
              let action = info["action"] as? String,
              let paths = info["paths"] as? [String] else { return }
        let urls = paths.map { URL(fileURLWithPath: $0) }
        dispatchExternalAction(action, urls: urls)
    }

    private func handleDeepLink(_ url: URL) {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let action = comps.host else { return }
        let paths = (comps.queryItems ?? []).filter { $0.name == "path" }.compactMap(\.value)
        let urls = paths.map { URL(fileURLWithPath: $0) }
        dispatchExternalAction(action, urls: urls)
    }

    private func dispatchExternalAction(_ action: String, urls: [URL]) {
        guard !urls.isEmpty else { return }
        switch action {
        case "mount":
            for u in urls { AppState.shared.mount(url: u, silent: false) }
        case "create":
            AppState.shared.prepareCreateFromURLs(urls)
            showMainWindow(silent: false)
        case "convert":
            AppState.shared.addURLsToQueue(urls)
            AppState.shared.batchOperation = .convert
            AppState.shared.activeTab = .convert
            showMainWindow(silent: false)
        case "extract":
            AppState.shared.addURLsToQueue(urls)
            AppState.shared.batchOperation = .extract
            AppState.shared.activeTab = .convert
            showMainWindow(silent: false)
        default:
            break
        }
    }

    // MARK: - Menu principal macOS

    private func buildMainMenu() {
        let mainMenu = NSMenu()

        // Menu Application
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        let about = NSMenuItem(title: L("about.menu"), action: #selector(openAbout), keyEquivalent: "")
        about.target = self
        appMenu.addItem(about)
        let upd = NSMenuItem(title: L("menu.checkUpdates"), action: #selector(checkUpdates), keyEquivalent: "")
        upd.target = self
        appMenu.addItem(upd)
        appMenu.addItem(.separator())
        let prefs = NSMenuItem(title: L("menu.settings"), action: #selector(openSettings), keyEquivalent: ",")
        prefs.target = self
        appMenu.addItem(prefs)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: L("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        // Menu Fichier
        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: "Fichier")
        let mount = NSMenuItem(title: L("menu.mountFile"), action: #selector(mountFile), keyEquivalent: "o")
        mount.target = self
        fileMenu.addItem(mount)
        let create = NSMenuItem(title: L("menu.createImage"), action: #selector(openCreate), keyEquivalent: "n")
        create.target = self
        fileMenu.addItem(create)
        let ejectAll = NSMenuItem(title: L("menu.ejectAll"), action: #selector(ejectAll), keyEquivalent: "e")
        ejectAll.keyEquivalentModifierMask = [.command, .option]
        ejectAll.target = self
        fileMenu.addItem(ejectAll)
        fileMenu.addItem(.separator())
        fileMenu.addItem(NSMenuItem(title: "Fermer", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        fileItem.submenu = fileMenu
        mainMenu.addItem(fileItem)

        // Menu Édition (pour Copier/Coller dans les champs)
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Édition")
        editMenu.addItem(NSMenuItem(title: "Couper", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "Copier", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "Coller", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "Tout sélectionner", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        // Menu Présentation (taille de l'interface)
        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: L("menu.view"))
        InterfaceZoom.addMenuItems(to: viewMenu, titles: (L("menu.zoomIn"), L("menu.zoomOut"), L("menu.zoomReset")), target: self,
                                   actions: (#selector(zoomIn), #selector(zoomOut), #selector(zoomReset)))
        viewItem.submenu = viewMenu
        mainMenu.addItem(viewItem)

        NSApp.mainMenu = mainMenu
    }

    @objc private func zoomIn() { LookPrefs.shared.step(1) }
    @objc private func zoomOut() { LookPrefs.shared.step(-1) }
    @objc private func zoomReset() { LookPrefs.shared.step(0) }
    @objc private func openAbout() { About.show() }
    @objc private func checkUpdates() { UpdateEngine.shared.checkNow() }
    @objc private func openSettings() { SettingsWindowController.shared.show(silent: false) }
    @objc private func mountFile() { AppState.shared.openMountFilePanel() }
    @objc private func openCreate() { AppState.shared.activeTab = .create; showMainWindow(silent: false) }
    @objc private func ejectAll() { AppState.shared.ejectAll() }

    // MARK: - Arguments de lancement silencieux & capture d'essai

    private func parseLaunchArguments() {
        let args = CommandLine.arguments
        var i = 1
        while i < args.count {
            switch args[i] {
            case "--silent":
                isSilentLaunch = true
            case "--capture":
                isSilentLaunch = true
                if i + 1 < args.count { captureDir = args[i + 1]; i += 1 }
            case "--theme":
                if i + 1 < args.count {
                    captureTheme = AppThemeChoice(rawValue: args[i + 1])
                    i += 1
                }
            case "--tab":
                if i + 1 < args.count {
                    captureTab = MainTab(rawValue: args[i + 1])
                    i += 1
                }
            case "--settings":
                captureSettings = true
            case "--about":
                captureAbout = true
            default:
                break
            }
            i += 1
        }
    }

    private func scheduleCaptureAndQuit(directory: String) {
        let dirURL = URL(fileURLWithPath: directory, isDirectory: true)
        try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            guard let self else { return }
            let suffix = self.captureTheme?.rawValue ?? "dark"
            let tabName = self.captureTab?.rawValue ?? "library"
            if let w = self.mainWindow {
                Self.captureWindow(w, to: dirURL.appendingPathComponent("main-\(tabName)-\(suffix).png"))
            }
            if self.captureSettings {
                SettingsWindowController.shared.show(silent: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    if let sw = SettingsWindowController.shared.currentWindow {
                        Self.captureWindow(sw, to: dirURL.appendingPathComponent("settings-\(suffix).png"))
                    }
                    if self.captureAbout {
                        About.show(silent: true)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                            if let aw = About.currentWindow {
                                Self.captureWindow(aw, to: dirURL.appendingPathComponent("about-\(suffix).png"))
                            }
                            NSApp.terminate(nil)
                        }
                    } else {
                        NSApp.terminate(nil)
                    }
                }
            } else if self.captureAbout {
                About.show(silent: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    if let aw = About.currentWindow {
                        Self.captureWindow(aw, to: dirURL.appendingPathComponent("about-\(suffix).png"))
                    }
                    NSApp.terminate(nil)
                }
            } else {
                NSApp.terminate(nil)
            }
        }
    }

    /// Capture complète de la fenêtre, boutons de fenêtre compris (`contentView.superview`).
    private static func captureWindow(_ window: NSWindow, to url: URL) {
        guard let rootView = window.contentView?.superview ?? window.contentView else { return }
        rootView.layoutSubtreeIfNeeded()
        let bounds = rootView.bounds
        guard bounds.width > 0, bounds.height > 0,
              let rep = rootView.bitmapImageRepForCachingDisplay(in: bounds) else { return }
        rootView.cacheDisplay(in: bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
        }
    }
}
