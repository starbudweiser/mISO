import Cocoa
import FinderSync

/// Extension Finder Sync embarquée dans mISO.app/Contents/PlugIns/mISOFinderSync.appex.
/// Ajoute directement au 1er niveau du clic droit Finder :
/// - Sur une image disque reconnue : Monter avec mISO, Convertir avec mISO…, Extraire le contenu avec mISO…
/// - Sur un dossier ou fichier : Créer une image disque avec mISO…
final class FinderSync: FIFinderSync {
    private static let supportedExtensions: Set<String> = [
        "iso", "udf", "isz", "dmg", "cdr", "toast", "sparseimage", "sparsebundle",
        "cue", "bin", "mdf", "mds", "nrg", "ccd", "ecm",
        "img", "raw", "vhd", "vhdx", "vmdk", "qcow2", "vdi", "chd"
    ]

    override init() {
        super.init()
        var roots: Set<URL> = [URL(fileURLWithPath: "/")]
        if let vols = try? FileManager.default.contentsOfDirectory(
            at: URL(fileURLWithPath: "/Volumes"),
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) {
            for v in vols { roots.insert(v) }
        }
        FIFinderSyncController.default().directoryURLs = roots
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind == .contextualMenuForItems || menuKind == .contextualMenuForContainer else {
            return nil
        }

        let selected = selectedItemURLs()
        guard !selected.isEmpty else { return nil }

        let allImages = selected.allSatisfy { Self.isDiskImage($0) }
        let menu = NSMenu(title: "mISO")

        if allImages {
            let mount = NSMenuItem(title: localized("mount"), action: #selector(mountSelected(_:)), keyEquivalent: "")
            mount.target = self
            menu.addItem(mount)

            let convert = NSMenuItem(title: localized("convert"), action: #selector(convertSelected(_:)), keyEquivalent: "")
            convert.target = self
            menu.addItem(convert)

            let extract = NSMenuItem(title: localized("extract"), action: #selector(extractSelected(_:)), keyEquivalent: "")
            extract.target = self
            menu.addItem(extract)
        } else {
            let create = NSMenuItem(title: localized("create"), action: #selector(createFromSelected(_:)), keyEquivalent: "")
            create.target = self
            menu.addItem(create)
        }
        return menu
    }

    @objc private func mountSelected(_ sender: AnyObject?) {
        sendToHost(action: "mount", urls: selectedItemURLs(), activate: false)
    }

    @objc private func convertSelected(_ sender: AnyObject?) {
        sendToHost(action: "convert", urls: selectedItemURLs(), activate: true)
    }

    @objc private func extractSelected(_ sender: AnyObject?) {
        sendToHost(action: "extract", urls: selectedItemURLs(), activate: true)
    }

    @objc private func createFromSelected(_ sender: AnyObject?) {
        sendToHost(action: "create", urls: selectedItemURLs(), activate: true)
    }

    private func selectedItemURLs() -> [URL] {
        let controller = FIFinderSyncController.default()
        if let items = controller.selectedItemURLs(), !items.isEmpty {
            return items
        }
        if let target = controller.targetedURL() {
            return [target]
        }
        return []
    }

    private static func isDiskImage(_ url: URL) -> Bool {
        supportedExtensions.contains(url.pathExtension.lowercased())
    }

    private func sendToHost(action: String, urls: [URL], activate: Bool) {
        guard !urls.isEmpty else { return }
        var comps = URLComponents()
        comps.scheme = "miso"
        comps.host = action
        comps.queryItems = urls.map { URLQueryItem(name: "path", value: $0.path) }
        guard let deepLink = comps.url else { return }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = activate
        NSWorkspace.shared.open(deepLink, configuration: config, completionHandler: nil)
    }

    private func localized(_ key: String) -> String {
        let code = String((Locale.preferredLanguages.first ?? "en").prefix(2)).lowercased()
        let table: [String: [String: String]] = [
            "fr": [
                "mount": "Monter avec mISO",
                "convert": "Convertir avec mISO…",
                "extract": "Extraire le contenu avec mISO…",
                "create": "Créer une image disque avec mISO…"
            ],
            "en": [
                "mount": "Mount with mISO",
                "convert": "Convert with mISO…",
                "extract": "Extract Contents with mISO…",
                "create": "Create Disk Image with mISO…"
            ],
            "es": [
                "mount": "Montar con mISO",
                "convert": "Convertir con mISO…",
                "extract": "Extraer contenido con mISO…",
                "create": "Crear imagen de disco con mISO…"
            ],
            "it": [
                "mount": "Monta con mISO",
                "convert": "Converti con mISO…",
                "extract": "Estrai contenuto con mISO…",
                "create": "Crea immagine disco con mISO…"
            ]
        ]
        return table[code]?[key] ?? table["en"]?[key] ?? key
    }
}
