import Foundation

/// Détection et exécution d'outils externes facultatifs (Homebrew / système).
public enum ExternalTools {
    private static let searchDirs = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]

    public static func locate(_ names: String...) -> String? {
        let fm = FileManager.default
        for name in names {
            for dir in searchDirs {
                let candidate = "\(dir)/\(name)"
                if fm.isExecutableFile(atPath: candidate) {
                    return candidate
                }
            }
        }
        return nil
    }

    /// Inventaire réel des moteurs disponibles sur la machine (affiché dans Réglages).
    public static func detectEngines() -> [ExternalEngineInfo] {
        [
            ExternalEngineInfo(id: "hdiutil", name: "macOS hdiutil / diskutil", subtitle: ".ISO .DMG .IMG .CDR .TOAST .SPARSE", path: "/usr/bin/hdiutil", builtIn: true),
            ExternalEngineInfo(id: "swift-optical", name: "Swift (CUE/MDF/NRG/ISZ/ECM)", subtitle: ".CUE/.BIN .MDF .NRG .CCD .ISZ .ECM", builtIn: true),
            ExternalEngineInfo(id: "qemu-img", name: "qemu-img (VHD/VMDK/QCOW2)", subtitle: ".VHD .VHDX .VMDK .QCOW2 .VDI", path: locate("qemu-img")),
            ExternalEngineInfo(id: "7zz", name: "7zz (extraction NTFS/ext4)", subtitle: ".ISO .UDF .DMG .VHD .WIM .NTFS", path: locate("7zz", "7z")),
            ExternalEngineInfo(id: "chdman", name: "chdman (MAME .CHD)", subtitle: ".CHD", path: locate("chdman")),
            ExternalEngineInfo(id: "xorriso", name: "xorriso (ISO amorçables)", subtitle: "El Torito / UEFI", path: locate("xorriso"))
        ]
    }

    /// Convertit une image VM (`.VHD`, `.VHDX`, `.VMDK`, `.QCOW2`, `.VDI`, `.IMG`) via `qemu-img`.
    public static func qemuConvert(sourceURL: URL, outputURL: URL, targetFormat: String) async throws {
        guard let qemu = locate("qemu-img") else {
            throw MISOError.missingTool("qemu-img", ".\(targetFormat.uppercased())")
        }
        try? FileManager.default.removeItem(at: outputURL)
        let formatFlag: String
        switch targetFormat.lowercased() {
        case "vhd": formatFlag = "vpc"
        case "vhdx": formatFlag = "vhdx"
        case "vmdk": formatFlag = "vmdk"
        case "qcow2": formatFlag = "qcow2"
        case "vdi": formatFlag = "vdi"
        default: formatFlag = "raw"
        }
        let res = try await ShellRunner.run(qemu, arguments: ["convert", "-O", formatFlag, sourceURL.path, outputURL.path])
        if res.status != 0 {
            throw MISOError.commandFailed("qemu-img convert", res.combinedOutput)
        }
    }

    /// Inspecte un disque virtuel via `qemu-img info --output=json`.
    public static func qemuInspect(url: URL) async -> (format: String?, virtualSize: Int64?) {
        guard let qemu = locate("qemu-img"),
              let res = try? await ShellRunner.run(qemu, arguments: ["info", "--output=json", url.path]),
              res.status == 0,
              let json = try? JSONSerialization.jsonObject(with: res.stdout) as? [String: Any] else {
            return (nil, nil)
        }
        let fmt = json["format"] as? String
        let vsize = json["virtual-size"] as? Int64
        return (fmt, vsize)
    }

    /// Convertit un `.CHD` (MAME) vers `.CUE/.BIN` via `chdman`.
    public static func chdExtract(sourceURL: URL, outputCueURL: URL) async throws {
        guard let chdman = locate("chdman") else {
            throw MISOError.missingTool("chdman", ".CHD")
        }
        let binURL = outputCueURL.deletingPathExtension().appendingPathExtension("bin")
        try? FileManager.default.removeItem(at: outputCueURL)
        try? FileManager.default.removeItem(at: binURL)
        let res = try await ShellRunner.run(chdman, arguments: ["extractcd", "-i", sourceURL.path, "-o", outputCueURL.path, "-ob", binURL.path, "-f"])
        if res.status != 0 {
            throw MISOError.commandFailed("chdman extractcd", res.combinedOutput)
        }
    }

    /// Extrait le contenu d'une image disque sans la monter (`7zz` prioritaire, sinon `bsdtar`).
    public static func extractContents(sourceURL: URL, destinationDir: URL) async throws {
        try FileManager.default.createDirectory(at: destinationDir, withIntermediateDirectories: true)
        if let sevenZip = locate("7zz", "7z") {
            let res = try await ShellRunner.run(sevenZip, arguments: ["x", "-y", "-o\(destinationDir.path)", sourceURL.path])
            if res.status == 0 { return }
        }
        let res = try await ShellRunner.run("/usr/bin/bsdtar", arguments: ["-xf", sourceURL.path, "-C", destinationDir.path])
        if res.status != 0 {
            throw MISOError.commandFailed("extract", res.combinedOutput)
        }
    }
}
