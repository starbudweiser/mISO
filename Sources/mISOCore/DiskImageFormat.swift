import Foundation

/// Famille visuelle de format (grille 2x2 dans la barre latérale).
public enum FormatFamily: String, CaseIterable, Codable, Identifiable, Sendable {
    case iso   // .iso, .udf, .isz
    case dmg   // .dmg, .cdr, .toast, .sparseimage, .sparsebundle
    case cue   // .cue, .bin, .mdf, .mds, .nrg, .ccd, .ecm
    case vm    // .img, .raw, .vhd, .vhdx, .vmdk, .qcow2, .vdi, .chd

    public var id: String { rawValue }
}

/// Tous les formats d'images disque reconnus par mISO.
public enum DiskImageFormat: String, CaseIterable, Codable, Identifiable, Sendable {
    case iso
    case udf
    case isz
    case dmg
    case cdr
    case toast
    case sparseimage
    case sparsebundle
    case cue
    case bin
    case mdf
    case mds
    case nrg
    case ccd
    case ecm
    case img
    case raw
    case vhd
    case vhdx
    case vmdk
    case qcow2
    case vdi
    case chd

    public var id: String { rawValue }

    /// Extension canonique sans point.
    public var ext: String { rawValue }

    /// Étiquette courte de tuile (3 lettres max).
    public var badgeText: String {
        switch self {
        case .iso, .udf: return "ISO"
        case .isz: return "ISZ"
        case .dmg: return "DMG"
        case .cdr, .toast: return "CDR"
        case .sparseimage, .sparsebundle: return "SPR"
        case .cue, .bin: return "CUE"
        case .mdf, .mds: return "MDF"
        case .nrg: return "NRG"
        case .ccd: return "CCD"
        case .ecm: return "ECM"
        case .img, .raw: return "IMG"
        case .vhd, .vhdx, .vmdk, .qcow2, .vdi: return "VM"
        case .chd: return "CHD"
        }
    }

    /// Couleur sémantique de tuile dans Socle standard.
    public enum TileTone: Sendable { case accent, success, warning, neutral }

    public var tileTone: TileTone {
        switch self {
        case .dmg, .cdr, .toast, .sparseimage, .sparsebundle: return .success
        case .mdf, .mds, .nrg, .ccd, .ecm, .isz: return .warning
        case .iso, .udf, .cue, .bin, .vhd, .vhdx, .vmdk, .qcow2, .vdi: return .accent
        case .img, .raw, .chd: return .neutral
        }
    }

    public var family: FormatFamily {
        switch self {
        case .iso, .udf, .isz:
            return .iso
        case .dmg, .cdr, .toast, .sparseimage, .sparsebundle:
            return .dmg
        case .cue, .bin, .mdf, .mds, .nrg, .ccd, .ecm:
            return .cue
        case .img, .raw, .vhd, .vhdx, .vmdk, .qcow2, .vdi, .chd:
            return .vm
        }
    }

    /// Libellé technique lisible (indépendant de la langue).
    public var technicalName: String {
        switch self {
        case .iso: return "ISO 9660 / UDF"
        case .udf: return "Universal Disk Format"
        case .isz: return "Compressed ISO (ISZ)"
        case .dmg: return "Apple Disk Image (UDIF)"
        case .cdr: return "DVD/CD-R Master"
        case .toast: return "Roxio Toast"
        case .sparseimage: return "Apple Sparse Image"
        case .sparsebundle: return "Apple Sparse Bundle"
        case .cue: return "CUE/BIN Optical Sheet"
        case .bin: return "Raw Binary Optical Track"
        case .mdf: return "Alcohol 120% (MDF/MDS)"
        case .mds: return "Alcohol 120% Descriptor"
        case .nrg: return "Nero Burning ROM"
        case .ccd: return "CloneCD Image"
        case .ecm: return "Error Code Modeler (ECM)"
        case .img: return "Raw Disk Image (.IMG)"
        case .raw: return "Raw Sector Image"
        case .vhd: return "Virtual Hard Disk (VHD)"
        case .vhdx: return "Hyper-V Disk (VHDX)"
        case .vmdk: return "VMware Disk (VMDK)"
        case .qcow2: return "QEMU Copy-On-Write (QCOW2)"
        case .vdi: return "VirtualBox Disk (VDI)"
        case .chd: return "MAME Compressed Hunks (CHD)"
        }
    }

    /// Moteur requis pour le montage.
    public enum MountBackend: Sendable {
        case hdiutilNative
        case opticalDecoderToISO
        case qemuImgToRaw
        case chdmanToISO
    }

    public var mountBackend: MountBackend {
        switch self {
        case .iso, .udf, .dmg, .cdr, .toast, .sparseimage, .sparsebundle, .img, .raw:
            return .hdiutilNative
        case .cue, .bin, .mdf, .mds, .nrg, .ccd, .isz, .ecm:
            return .opticalDecoderToISO
        case .vhd, .vhdx, .vmdk, .qcow2, .vdi:
            return .qemuImgToRaw
        case .chd:
            return .chdmanToISO
        }
    }

    /// Toutes les extensions reconnues (en minuscules).
    public static let allExtensions: Set<String> = Set(allCases.map(\.ext))

    /// Détection d'un format à partir de son URL (extension + signature binaire si ambigu).
    public static func detect(url: URL) -> DiskImageFormat? {
        let ext = url.pathExtension.lowercased()
        if let direct = DiskImageFormat(rawValue: ext) {
            // Vérifie si un .img est en fait accompagné d'un .ccd (CloneCD)
            if direct == .img {
                let ccd = url.deletingPathExtension().appendingPathExtension("ccd")
                if FileManager.default.fileExists(atPath: ccd.path) {
                    return .ccd
                }
            }
            return direct
        }
        return detectByMagicBytes(url: url)
    }

    /// Inspection des octets magiques pour identifier un fichier sans extension connue.
    public static func detectByMagicBytes(url: URL) -> DiskImageFormat? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        guard let head = try? fh.read(upToCount: 4096), head.count >= 8 else { return nil }

        // QCOW2: "QFI\xfb"
        if head.starts(with: [0x51, 0x46, 0x49, 0xFB]) { return .qcow2 }
        // VMDK: "KDMV"
        if head.starts(with: [0x4B, 0x44, 0x4D, 0x56]) { return .vmdk }
        // VHDX: "vhdxfile"
        if head.starts(with: Array("vhdxfile".utf8)) { return .vhdx }
        // CHD: "MComprHD"
        if head.starts(with: Array("MComprHD".utf8)) { return .chd }
        // ISZ: "IsZ!"
        if head.starts(with: Array("IsZ!".utf8)) { return .isz }
        // ECM: "ECM\0"
        if head.starts(with: [0x45, 0x43, 0x4D, 0x00]) { return .ecm }
        // VDI: "<<< Oracle VM VirtualBox Disk Image >>>" or "<<< Sun"
        if head.count >= 64, let s = String(data: head.prefix(40), encoding: .ascii), s.contains("VirtualBox Disk Image") {
            return .vdi
        }

        // ISO 9660 primary volume descriptor at offset 0x8001 ("CD001")
        if (try? fh.seek(toOffset: 0x8001)) != nil,
           let sig = try? fh.read(upToCount: 5),
           sig == Data("CD001".utf8) {
            return .iso
        }

        // UDIF DMG koly footer (512 bytes from end) or NRG footer (12 bytes from end) or VHD ("conectix")
        if let size = try? fh.seekToEnd(), size >= 512 {
            try? fh.seek(toOffset: size - 512)
            if let tail = try? fh.read(upToCount: 512) {
                if tail.starts(with: Array("koly".utf8)) { return .dmg }
                if tail.starts(with: Array("conectix".utf8)) { return .vhd }
                if tail.count >= 12 {
                    let last12 = tail.suffix(12)
                    if last12.starts(with: Array("NER5".utf8)) { return .nrg }
                    let last8 = tail.suffix(8)
                    if last8.starts(with: Array("NERO".utf8)) { return .nrg }
                }
            }
        }
        return nil
    }
}

/// Formats proposés en création d'image disque.
public enum CreateOutputFormat: String, CaseIterable, Identifiable, Sendable {
    case iso
    case dmg
    case img
    case cdr
    case cueBin
    case sparse

    public var id: String { rawValue }

    public var extLabel: String {
        switch self {
        case .iso: return ".ISO"
        case .dmg: return ".DMG"
        case .img: return ".IMG"
        case .cdr: return ".CDR"
        case .cueBin: return ".CUE / .BIN"
        case .sparse: return ".SPARSE"
        }
    }

    public var fileExtension: String {
        switch self {
        case .iso: return "iso"
        case .dmg: return "dmg"
        case .img: return "img"
        case .cdr: return "cdr"
        case .cueBin: return "cue"
        case .sparse: return "sparseimage"
        }
    }

    public var diskFormat: DiskImageFormat {
        switch self {
        case .iso: return .iso
        case .dmg: return .dmg
        case .img: return .img
        case .cdr: return .cdr
        case .cueBin: return .cue
        case .sparse: return .sparseimage
        }
    }
}

/// Formats proposés en conversion.
public enum ConvertTargetFormat: String, CaseIterable, Identifiable, Sendable {
    case iso
    case dmg
    case img
    case cdr
    case vhd
    case qcow2

    public var id: String { rawValue }

    public var extLabel: String { ".\(rawValue.uppercased())" }

    public var fileExtension: String { rawValue }

    public var requiresQemu: Bool {
        self == .vhd || self == .qcow2
    }
}
