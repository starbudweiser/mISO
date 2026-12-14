import Foundation

/// Résultat d'exécution d'un sous-processus système.
public struct ProcessResult: Sendable {
    public let status: Int32
    public let stdout: Data
    public let stderr: Data

    public var stdoutString: String { String(decoding: stdout, as: UTF8.self) }
    public var stderrString: String { String(decoding: stderr, as: UTF8.self) }
    public var combinedOutput: String {
        let out = stdoutString.trimmingCharacters(in: .whitespacesAndNewlines)
        let err = stderrString.trimmingCharacters(in: .whitespacesAndNewlines)
        if err.isEmpty { return out }
        if out.isEmpty { return err }
        return "\(out)\n\(err)"
    }
}

/// Exécution asynchrone sûre d'un outil système (jamais sur le thread principal).
public enum ShellRunner {
    public static func run(
        _ executable: String,
        arguments: [String],
        stdinData: Data? = nil
    ) async throws -> ProcessResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments

                let outPipe = Pipe()
                let errPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = errPipe

                var inPipe: Pipe?
                if stdinData != nil {
                    let p = Pipe()
                    process.standardInput = p
                    inPipe = p
                }

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: MISOError.commandFailed(executable, error.localizedDescription))
                    return
                }

                if let stdinData, let inPipe {
                    inPipe.fileHandleForWriting.write(stdinData)
                    try? inPipe.fileHandleForWriting.close()
                }

                var outData = Data()
                var errData = Data()
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }
                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }

                process.waitUntilExit()
                group.wait()
                continuation.resume(returning: ProcessResult(status: process.terminationStatus, stdout: outData, stderr: errData))
            }
        }
    }
}

/// Interface native macOS avec `hdiutil` et `diskutil`.
public enum HdiutilEngine {
    private static let hdiutil = "/usr/bin/hdiutil"
    private static let diskutil = "/usr/sbin/diskutil"

    /// Liste toutes les images disque actuellement montées sur le Mac.
    public static func listMountedImages() async -> [MountedVolumeInfo] {
        guard let res = try? await ShellRunner.run(hdiutil, arguments: ["info", "-plist"]),
              res.status == 0,
              let plist = try? PropertyListSerialization.propertyList(from: res.stdout, format: nil) as? [String: Any],
              let images = plist["images"] as? [[String: Any]] else {
            return []
        }

        var results: [MountedVolumeInfo] = []
        for entry in images {
            guard let rawPath = entry["image-path"] as? String else { continue }
            let imagePath = URL(fileURLWithPath: rawPath).standardizedFileURL.path
            let readOnly = !(entry["writeable"] as? Bool ?? false)
            let entities = entry["system-entities"] as? [[String: Any]] ?? []

            var deviceNode = ""
            var mountPoint = ""
            var parts: [PartitionInfo] = []

            for entity in entities {
                let dev = entity["dev-entry"] as? String ?? ""
                let hint = entity["content-hint"] as? String ?? ""
                let mp = entity["mount-point"] as? String

                if deviceNode.isEmpty, !dev.isEmpty {
                    deviceNode = dev
                }
                if let mp, !mp.isEmpty {
                    if mountPoint.isEmpty { mountPoint = mp }
                    let volName = URL(fileURLWithPath: mp).lastPathComponent
                    parts.append(PartitionInfo(label: volName, detail: hint.isEmpty ? "Volume" : hint))
                } else if !hint.isEmpty, !hint.hasPrefix("GUID_partition"), !hint.hasPrefix("FDisk_partition"), !hint.hasPrefix("Apple_partition_map") {
                    parts.append(PartitionInfo(label: dev.replacingOccurrences(of: "/dev/", with: ""), detail: hint))
                }
            }

            if !deviceNode.isEmpty {
                results.append(MountedVolumeInfo(
                    imagePath: imagePath,
                    deviceNode: deviceNode,
                    mountPoint: mountPoint.isEmpty ? deviceNode : mountPoint,
                    readOnly: readOnly,
                    partitions: parts
                ))
            }
        }
        return results
    }

    /// Monte une image prise en charge directement par `hdiutil`.
    public static func attach(
        url: URL,
        readOnly: Bool = true,
        password: String? = nil
    ) async throws -> MountedVolumeInfo {
        var args = ["attach", url.path, "-plist", "-noverify", "-noautoopen"]
        args.append(readOnly ? "-readonly" : "-readwrite")
        var stdinData: Data?
        if let password {
            args.append("-stdinpass")
            stdinData = Data((password + "\0").utf8)
        }

        let res = try await ShellRunner.run(hdiutil, arguments: args, stdinData: stdinData)
        if res.status != 0 {
            let err = res.stderrString.trimmingCharacters(in: .whitespacesAndNewlines)
            if err.localizedCaseInsensitiveContains("Authentication") || err.localizedCaseInsensitiveContains("passphrase") {
                throw MISOError.passwordRequired
            }
            throw MISOError.commandFailed("hdiutil attach", err)
        }

        if let plist = try? PropertyListSerialization.propertyList(from: res.stdout, format: nil) as? [String: Any],
           let entities = plist["system-entities"] as? [[String: Any]] {
            var devNode = ""
            var mountPoint = ""
            var parts: [PartitionInfo] = []
            for entity in entities {
                let dev = entity["dev-entry"] as? String ?? ""
                let hint = entity["content-hint"] as? String ?? ""
                if devNode.isEmpty, !dev.isEmpty { devNode = dev }
                if let mp = entity["mount-point"] as? String, !mp.isEmpty {
                    if mountPoint.isEmpty { mountPoint = mp }
                    parts.append(PartitionInfo(label: URL(fileURLWithPath: mp).lastPathComponent, detail: hint))
                }
            }
            if !devNode.isEmpty {
                return MountedVolumeInfo(
                    imagePath: url.standardizedFileURL.path,
                    deviceNode: devNode,
                    mountPoint: mountPoint.isEmpty ? devNode : mountPoint,
                    readOnly: readOnly,
                    partitions: parts
                )
            }
        }

        // Si le plist n'avait pas le point de montage, on relit `hdiutil info`
        let all = await listMountedImages()
        if let found = all.first(where: { $0.imagePath == url.standardizedFileURL.path }) {
            return found
        }
        throw MISOError.commandFailed("hdiutil attach", res.combinedOutput)
    }

    /// Éjecte un volume ou un nœud disque `/dev/diskX`.
    public static func detach(target: String, force: Bool = false) async throws {
        var args = ["detach", target]
        if force { args.append("-force") }
        let res = try await ShellRunner.run(hdiutil, arguments: args)
        if res.status != 0 {
            let fallback = try await ShellRunner.run(diskutil, arguments: ["eject", target])
            if fallback.status != 0 {
                throw MISOError.commandFailed("hdiutil detach", res.combinedOutput)
            }
        }
    }

    /// Inspecte les métadonnées `hdiutil imageinfo -plist`.
    public static func inspect(url: URL) async -> (formatDesc: String?, encrypted: Bool, partitions: [PartitionInfo]) {
        guard let res = try? await ShellRunner.run(hdiutil, arguments: ["imageinfo", "-plist", url.path]),
              res.status == 0,
              let plist = try? PropertyListSerialization.propertyList(from: res.stdout, format: nil) as? [String: Any] else {
            return (nil, false, [])
        }
        let formatDesc = plist["Format Description"] as? String ?? plist["Format"] as? String
        let props = plist["Properties"] as? [String: Any] ?? [:]
        let encrypted = props["Encrypted"] as? Bool ?? false
        var parts: [PartitionInfo] = []
        if let partitionsDict = plist["Partitions"] as? [String: Any],
           let list = partitionsDict["partitions"] as? [[String: Any]] {
            for p in list {
                let name = p["partition-name"] as? String ?? ""
                let hint = p["partition-hint"] as? String ?? ""
                let length = p["partition-length"] as? Int64
                if hint.contains("Free") || hint.contains("partition_map") || hint.contains("Protective") { continue }
                let bytes = length.map { $0 * 512 }
                parts.append(PartitionInfo(
                    label: name.isEmpty ? hint : name,
                    detail: hint,
                    sizeBytes: bytes
                ))
            }
        }
        return (formatDesc, encrypted, parts)
    }

    /// Crée un `.ISO` hybride (ISO 9660 + Joliet + UDF) depuis un dossier.
    public static func makeHybridISO(sourceFolder: URL, outputURL: URL, volumeName: String) async throws {
        try? FileManager.default.removeItem(at: outputURL)
        let args = [
            "makehybrid",
            "-iso", "-joliet", "-udf",
            "-default-volume-name", volumeName.isEmpty ? "MISO_DISC" : volumeName,
            "-o", outputURL.path,
            sourceFolder.path
        ]
        let res = try await ShellRunner.run(hdiutil, arguments: args)
        if res.status != 0 {
            throw MISOError.commandFailed("hdiutil makehybrid", res.combinedOutput)
        }
    }

    /// Crée une image `.DMG`, `.CDR`, `.IMG` ou `.SPARSEIMAGE` depuis un dossier ou vierge.
    public static func createImage(
        sourceFolder: URL?,
        blankSizeMB: Int?,
        outputURL: URL,
        volumeName: String,
        hdiutilFormat: String,
        fileSystem: String,
        encryption: ImageEncryption,
        password: String
    ) async throws {
        try? FileManager.default.removeItem(at: outputURL)
        var args = ["create", "-ov", "-volname", volumeName.isEmpty ? "MISO_DISC" : volumeName, "-format", hdiutilFormat]
        if let sourceFolder {
            args.append(contentsOf: ["-srcfolder", sourceFolder.path])
        } else if let blankSizeMB {
            args.append(contentsOf: ["-size", "\(max(1, blankSizeMB))m", "-fs", fileSystem])
        }
        var stdinData: Data?
        if encryption != .none {
            guard !password.isEmpty else { throw MISOError.passwordRequired }
            args.append(contentsOf: ["-encryption", encryption.rawValue, "-stdinpass"])
            stdinData = Data((password + "\0").utf8)
        }
        args.append(outputURL.path)

        let res = try await ShellRunner.run(hdiutil, arguments: args, stdinData: stdinData)
        if res.status != 0 {
            throw MISOError.commandFailed("hdiutil create", res.combinedOutput)
        }

        // hdiutil ajoute parfois .cdr ou .dmg au nom si l'extension demandée est .img
        if !FileManager.default.fileExists(atPath: outputURL.path) {
            for suffix in [".cdr", ".dmg", ".sparseimage"] {
                let alt = URL(fileURLWithPath: outputURL.path + suffix)
                if FileManager.default.fileExists(atPath: alt.path) {
                    try FileManager.default.moveItem(at: alt, to: outputURL)
                    break
                }
            }
        }
    }

    /// Convertit une image compatible `hdiutil` vers un format cible (`UDTO`, `ULFO`, `UDZO`, `UDRW`).
    public static func convert(sourceURL: URL, outputURL: URL, hdiutilFormat: String) async throws {
        try? FileManager.default.removeItem(at: outputURL)
        let args = ["convert", sourceURL.path, "-format", hdiutilFormat, "-ov", "-o", outputURL.path]
        let res = try await ShellRunner.run(hdiutil, arguments: args)
        if res.status != 0 {
            throw MISOError.commandFailed("hdiutil convert", res.combinedOutput)
        }
        if !FileManager.default.fileExists(atPath: outputURL.path) {
            for suffix in [".cdr", ".dmg", ".sparseimage"] {
                let alt = URL(fileURLWithPath: outputURL.path + suffix)
                if FileManager.default.fileExists(atPath: alt.path) {
                    try FileManager.default.moveItem(at: alt, to: outputURL)
                    break
                }
            }
        }
    }

    /// Liste les volumes montés sous `/Volumes` disponibles comme source de capture.
    public static func listCaptureableVolumes() -> [URL] {
        let root = URL(fileURLWithPath: "/Volumes")
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isVolumeKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return items.filter { url in
            let vals = try? url.resourceValues(forKeys: [.isSymbolicLinkKey])
            return vals?.isSymbolicLink != true
        }.sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }
}
