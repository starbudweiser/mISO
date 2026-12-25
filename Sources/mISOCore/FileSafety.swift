import Darwin
import Foundation

/// Règles d'écriture de mISO : aucune opération ne détruit sa source, rien n'est écrit
/// directement à destination, et un fichier existant n'est remplacé que sur confirmation.
public enum FileSafety {
    /// Vrai aussi pour un lien symbolique cassé.
    public static func exists(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0
    }

    /// Même fichier réel : casse différente, lien symbolique ou lien physique compris.
    public static func isSameFile(_ a: URL, _ b: URL) -> Bool {
        var infoA = stat()
        var infoB = stat()
        guard stat(a.path, &infoA) == 0, stat(b.path, &infoB) == 0 else { return false }
        return infoA.st_dev == infoB.st_dev && infoA.st_ino == infoB.st_ino
    }

    /// Vrai si écrire `output` toucherait l'une des sources (elle-même, son contenu ou son parent).
    public static func conflicts(_ output: URL, with sources: [URL]) -> Bool {
        sources.contains { source in
            isSameFile(output, source)
                || (isDirectory(source) && isInside(output, source))
                || (isDirectory(output) && isInside(source, output))
        }
    }

    /// Tous les fichiers qui composent une image (feuille et données associées).
    public static func sourceFiles(for url: URL) -> [URL] {
        var files = [url]
        let stem = url.deletingPathExtension()
        func sibling(_ ext: String) -> URL { stem.appendingPathExtension(ext) }
        func cueData(_ cue: URL) -> [URL] {
            ((try? OpticalDecoders.parseCueSheet(url: cue)) ?? [])
                .map { OpticalDecoders.resolveBinURL(cueURL: cue, fileName: $0.fileName) }
        }
        switch url.pathExtension.lowercased() {
        case "cue": files += cueData(url)
        case "bin": files += [sibling("cue")] + cueData(sibling("cue"))
        case "mds", "mdf": files += [sibling("mds"), sibling("mdf")]
        case "ccd", "img", "sub": files += [sibling("ccd"), sibling("img"), sibling("sub")]
        case "vmdk": files += vmdkExtents(url)
        default: break
        }
        return files
    }

    /// Premier nom libre « nom », « nom 2 », « nom 3 »… pour lequel aucune des sorties n'existe.
    public static func freeURL(
        _ preferred: URL,
        isDirectory: Bool = false,
        outputs: (URL) -> [URL] = { [$0] }
    ) -> URL {
        let ext = isDirectory ? "" : preferred.pathExtension
        let name = preferred.lastPathComponent
        let base = ext.isEmpty ? name : String(name.dropLast(ext.count + 1))
        let parent = preferred.deletingLastPathComponent()
        var candidate = preferred
        var n = 2
        while outputs(candidate).contains(where: exists) {
            let next = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            candidate = parent.appendingPathComponent(next, isDirectory: isDirectory)
            n += 1
        }
        return candidate
    }

    /// Les moteurs d'écriture n'effacent ni ne tronquent jamais un fichier existant.
    static func requireAbsent(_ url: URL) throws {
        if exists(url) { throw MISOError.outputExists(url.lastPathComponent) }
    }

    /// Écrit les sorties dans un dossier temporaire voisin, puis les met en place après succès.
    /// `body` reçoit les chemins temporaires (mêmes noms) ; les sorties non produites sont ignorées.
    /// Retourne les destinations réellement écrites.
    @discardableResult
    static func write(
        to targets: [URL],
        replaceExisting: Bool = false,
        protecting sources: [URL],
        _ body: ([URL]) async throws -> Void
    ) async throws -> [URL] {
        let fm = FileManager.default
        for target in targets {
            let name = target.lastPathComponent
            if conflicts(target, with: sources) { throw MISOError.outputIsSource(name) }
            guard exists(target) else { continue }
            if !replaceExisting { throw MISOError.outputExists(name) }
            if isDirectory(target), target.pathExtension.lowercased() != "sparsebundle" {
                throw MISOError.outputIsFolder(name)
            }
        }
        let parent = targets[0].deletingLastPathComponent()
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".miso-tmp-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        var keepStaging = false
        defer { if !keepStaging { try? fm.removeItem(at: staging) } }

        let staged = targets.map { staging.appendingPathComponent($0.lastPathComponent) }
        try await body(staged)

        let produced = zip(staged, targets).filter { exists($0.0) }
        guard !produced.isEmpty else { throw MISOError.commandFailed("output", "") }

        var backups: [(original: URL, backup: URL)] = []
        var placed: [(final: URL, temp: URL)] = []
        do {
            for (index, pair) in produced.enumerated() {
                let (temp, final) = pair
                if replaceExisting, exists(final) {
                    let backup = staging.appendingPathComponent("previous-\(index)")
                    try move(final, to: backup)
                    backups.append((final, backup))
                }
                try move(temp, to: final)
                placed.append((final, temp))
            }
        } catch {
            for item in placed { try? move(item.final, to: item.temp) }
            for item in backups {
                do { try move(item.backup, to: item.original) } catch { keepStaging = true }
            }
            throw error
        }
        return produced.map(\.1)
    }

    /// Renommage qui refuse d'écraser.
    private static func move(_ source: URL, to destination: URL) throws {
        if renamex_np(source.path, destination.path, UInt32(RENAME_EXCL)) == 0 { return }
        var code = errno
        // Certains volumes (réseau, exFAT) ne savent pas faire de renommage exclusif.
        if code == ENOTSUP || code == EINVAL {
            try requireAbsent(destination)
            if rename(source.path, destination.path) == 0 { return }
            code = errno
        }
        if code == EEXIST { throw MISOError.outputExists(destination.lastPathComponent) }
        throw MISOError.commandFailed("rename", String(cString: strerror(code)))
    }

    private static func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    private static func isInside(_ url: URL, _ directory: URL) -> Bool {
        var current = canonical(url)
        while true {
            if isSameFile(current, directory) { return true }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path || current.path == "/" { return false }
            current = parent
        }
    }

    /// Chemin réel, même si la fin du chemin n'existe pas encore.
    private static func canonical(_ url: URL) -> URL {
        if let real = realpath(url.path, nil) {
            defer { free(real) }
            return URL(fileURLWithPath: String(cString: real))
        }
        if url.path == "/" { return url }
        return canonical(url.deletingLastPathComponent()).appendingPathComponent(url.lastPathComponent)
    }

    /// Fichiers d'extension cités par un descripteur VMDK fractionné.
    private static func vmdkExtents(_ url: URL) -> [URL] {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 65_536)) ?? Data()
        let text = String(decoding: head, as: UTF8.self)
        return text.split(whereSeparator: \.isNewline)
            .filter { $0.hasPrefix("RW ") || $0.hasPrefix("RDONLY ") }
            .compactMap { line in
                let parts = line.split(separator: "\"")
                guard parts.count >= 2 else { return nil }
                return url.deletingLastPathComponent().appendingPathComponent(String(parts[1]))
            }
    }
}
