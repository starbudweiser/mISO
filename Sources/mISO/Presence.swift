import AppKit
import mISOCore

/// Gère la présence système (Dock + barre de menus couleur) et le fournisseur NSServices.
/// Règle Socle : jamais `statusItem.menu` ; ouverture par `statusItem.socleShow(menu)`.
@MainActor
final class PresenceController: NSObject {
    static let shared = PresenceController()

    private var statusItem: NSStatusItem?
    var onOpenMainWindow: (() -> Void)?
    var onOpenCreate: (() -> Void)?
    var onOpenConvert: (() -> Void)?
    var onOpenSettings: (() -> Void)?

    func apply(mode: PresenceMode, silent: Bool = false) {
        switch mode {
        case .both:
            if !silent { NSApp.setActivationPolicy(.regular) }
            ensureStatusItem()
        case .dockOnly:
            if !silent { NSApp.setActivationPolicy(.regular) }
            removeStatusItem()
        case .menuBarOnly:
            NSApp.setActivationPolicy(.accessory)
            ensureStatusItem()
        }
        rebuildStatusMenu()
    }

    private func ensureStatusItem() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.menu = nil // Règle Socle multi-écrans : jamais assigner statusItem.menu
        if let button = item.button {
            button.image = Self.makeColorDiscIcon()
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(statusButtonClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = Brand.name
        }
        statusItem = item
    }

    private func removeStatusItem() {
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    func rebuildStatusMenu() {
        guard let button = statusItem?.button else { return }
        let count = AppState.shared.mountedItems.count
        if count > 0 {
            let font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
            button.attributedTitle = NSAttributedString(string: " \(count)", attributes: [.font: font])
        } else {
            button.title = ""
        }
    }

    @objc private func statusButtonClicked() {
        guard let item = statusItem else { return }
        let menu = buildMenu()
        item.socleShow(menu)
    }

    /// Construit le menu déroulant (règle Socle : « mISO » en texte normal, sans lettre colorée).
    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        let state = AppState.shared
        let mounted = state.mountedItems

        let header = NSMenuItem(
            title: mounted.isEmpty ? L("menu.noneMounted") : L("menu.mountedHeader", mounted.count),
            action: nil,
            keyEquivalent: ""
        )
        header.isEnabled = false
        menu.addItem(header)

        for img in mounted {
            let volName = img.mountPoint.map { URL(fileURLWithPath: $0).lastPathComponent } ?? img.fileName
            let item = NSMenuItem(
                title: "\(volName) (.\(img.format.ext.uppercased()))  —  \(L("menu.eject")) ⏏",
                action: #selector(ejectMountedItem(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = img.id
            menu.addItem(item)
        }

        if !mounted.isEmpty {
            let ejectAll = NSMenuItem(title: L("menu.ejectAll"), action: #selector(ejectAllAction), keyEquivalent: "e")
            ejectAll.keyEquivalentModifierMask = [.command, .option]
            ejectAll.target = self
            menu.addItem(ejectAll)
        }

        menu.addItem(.separator())

        let quickHeader = NSMenuItem(title: L("menu.quickActions"), action: nil, keyEquivalent: "")
        quickHeader.isEnabled = false
        menu.addItem(quickHeader)

        let mountFile = NSMenuItem(title: L("menu.mountFile"), action: #selector(mountFileAction), keyEquivalent: "o")
        mountFile.target = self
        menu.addItem(mountFile)

        let createImg = NSMenuItem(title: L("menu.createImage"), action: #selector(createAction), keyEquivalent: "n")
        createImg.target = self
        menu.addItem(createImg)

        let convImg = NSMenuItem(title: L("menu.convertImage"), action: #selector(convertAction), keyEquivalent: "C")
        convImg.target = self
        menu.addItem(convImg)

        menu.addItem(.separator())

        let openApp = NSMenuItem(title: L("menu.openApp"), action: #selector(openMainAction), keyEquivalent: "1")
        openApp.target = self
        menu.addItem(openApp)

        let settings = NSMenuItem(title: L("menu.settings"), action: #selector(settingsAction), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        let updates = NSMenuItem(title: L("menu.checkUpdates"), action: #selector(checkUpdatesAction), keyEquivalent: "")
        updates.target = self
        menu.addItem(updates)

        menu.addItem(.separator())

        let about = NSMenuItem(title: L("about.menu"), action: #selector(aboutAction), keyEquivalent: "")
        about.target = self
        menu.addItem(about)

        let quit = NSMenuItem(title: L("menu.quit"), action: #selector(quitAction), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        return menu
    }

    @objc private func ejectMountedItem(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let item = AppState.shared.items.first(where: { $0.id == id }) else { return }
        AppState.shared.eject(item)
    }

    @objc private func ejectAllAction() { AppState.shared.ejectAll() }
    @objc private func mountFileAction() { onOpenMainWindow?(); AppState.shared.openMountFilePanel() }
    @objc private func createAction() { onOpenCreate?() }
    @objc private func convertAction() { onOpenConvert?() }
    @objc private func openMainAction() { onOpenMainWindow?() }
    @objc private func settingsAction() { onOpenSettings?() }
    @objc private func checkUpdatesAction() { UpdateEngine.shared.checkNow() }
    @objc private func aboutAction() { About.show() }
    @objc private func quitAction() { NSApp.terminate(nil) }

    /// Silhouette disque couleur (sans carré de fond) pour la barre de menus.
    static func makeColorDiscIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            // Disque cyan dégradé léger
            let outer = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1))
            let grad = NSGradient(
                starting: NSColor(srgbRed: 0x56 / 255.0, green: 0xcc / 255.0, blue: 0xf2 / 255.0, alpha: 1),
                ending: NSColor(srgbRed: 0x0e / 255.0, green: 0x74 / 255.0, blue: 0x90 / 255.0, alpha: 1)
            )
            grad?.draw(in: outer, angle: -45)

            // Reflet optique blanc
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: 5.5, startAngle: 10, endAngle: 80)
            arc.lineWidth = 1.6
            arc.lineCapStyle = .round
            NSColor.white.withAlphaComponent(0.9).setStroke()
            arc.stroke()

            // Trou central découpé (transparent)
            NSGraphicsContext.current?.compositingOperation = .clear
            let hole = NSBezierPath(ovalIn: NSRect(x: center.x - 2.6, y: center.y - 2.6, width: 5.2, height: 5.2))
            hole.fill()
            return true
        }
        img.isTemplate = false
        return img
    }

    // MARK: - Fournisseur NSServices (Service système macOS)

    @objc func mountDiskImages(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls = extractURLs(from: pboard)
        guard !urls.isEmpty else { return }
        for u in urls {
            AppState.shared.mount(url: u, silent: false)
        }
    }

    @objc func createDiskImageFromSelection(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls = extractURLs(from: pboard)
        guard !urls.isEmpty else { return }
        AppState.shared.prepareCreateFromURLs(urls)
        onOpenMainWindow?()
    }

    private func extractURLs(from pboard: NSPasteboard) -> [URL] {
        if let objects = pboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] {
            return objects
        }
        return []
    }
}
