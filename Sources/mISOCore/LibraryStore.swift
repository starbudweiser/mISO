import Foundation

/// Persistance JSON de la bibliothèque mISO et gestion du cache temporaire.
/// Isole automatiquement les données pour l'édition `.dev` (règle Socle « Build de test »).
public final class LibraryStore {
    public let isDevEdition: Bool
    public let supportDir: URL
    public let cacheDir: URL
    public let libraryFile: URL

    public init(bundleID: String? = Bundle.main.bundleIdentifier) {
        let dev = (bundleID ?? "").hasSuffix(".dev")
        self.isDevEdition = dev
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first!
        self.supportDir = appSupport.appendingPathComponent(dev ? "mISO Dev" : "mISO", isDirectory: true)
        self.cacheDir = caches.appendingPathComponent(dev ? "mISO-dev" : "mISO", isDirectory: true)
        self.libraryFile = supportDir.appendingPathComponent("library.json")
        try? fm.createDirectory(at: supportDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    public func load() -> [DiskImageItem] {
        guard let data = try? Data(contentsOf: libraryFile) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([DiskImageItem].self, from: data)) ?? []
    }

    public func save(_ items: [DiskImageItem]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(items) else { return }
        try? data.write(to: libraryFile, options: .atomic)
    }

    /// Taille totale occupée par le cache des conversions à la volée.
    public func cacheSizeBytes() -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: cacheDir, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) else {
            return 0
        }
        var sum: Int64 = 0
        for case let url as URL in enumerator {
            if let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize {
                sum += Int64(size)
            }
        }
        return sum
    }

    /// Supprime les fichiers temporaires du cache qui ne sont pas montés.
    public func clearCache(keeping mountedBackingPaths: Set<String>) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: nil) else { return }
        for f in files where !mountedBackingPaths.contains(f.standardizedFileURL.path) {
            try? fm.removeItem(at: f)
        }
    }

    public var abbreviatedCachePath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if cacheDir.path.hasPrefix(home) {
            return "~" + cacheDir.path.dropFirst(home.count)
        }
        return cacheDir.path
    }
}
