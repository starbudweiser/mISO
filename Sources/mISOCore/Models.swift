import Foundation

/// Partition ou piste détectée à l'intérieur d'une image disque.
public struct PartitionInfo: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var detail: String
    public var sizeBytes: Int64?
    public var sizeText: String

    public init(id: String = UUID().uuidString, label: String, detail: String, sizeBytes: Int64? = nil, sizeText: String? = nil) {
        self.id = id
        self.label = label
        self.detail = detail
        self.sizeBytes = sizeBytes
        if let sizeText {
            self.sizeText = sizeText
        } else if let sizeBytes {
            self.sizeText = Formatters.byteString(sizeBytes)
        } else {
            self.sizeText = "—"
        }
    }
}

/// Volume actuellement monté par macOS (détecté via `hdiutil info -plist`).
public struct MountedVolumeInfo: Equatable, Hashable, Sendable {
    public var imagePath: String
    public var deviceNode: String      // ex: /dev/disk4
    public var mountPoint: String      // ex: /Volumes/Ubuntu 24.04
    public var readOnly: Bool
    public var partitions: [PartitionInfo]

    public init(imagePath: String, deviceNode: String, mountPoint: String, readOnly: Bool, partitions: [PartitionInfo] = []) {
        self.imagePath = imagePath
        self.deviceNode = deviceNode
        self.mountPoint = mountPoint
        self.readOnly = readOnly
        self.partitions = partitions
    }
}

/// Élément suivi dans la bibliothèque mISO.
public struct DiskImageItem: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var path: String
    public var format: DiskImageFormat
    public var sizeBytes: Int64
    public var fileSystem: String
    public var note: String
    public var isEncrypted: Bool
    public var isPinned: Bool
    public var addedAt: Date
    public var lastMountedAt: Date?
    public var sha256: String?
    public var partitions: [PartitionInfo]

    // État dynamique de montage (non persisté)
    public var isMounted: Bool = false
    public var mountPoint: String?
    public var deviceNode: String?
    public var isReadOnly: Bool = true
    public var cachedBackingPath: String?

    enum CodingKeys: String, CodingKey {
        case id, path, format, sizeBytes, fileSystem, note, isEncrypted, isPinned, addedAt, lastMountedAt, sha256, partitions
    }

    public init(
        id: UUID = UUID(),
        path: String,
        format: DiskImageFormat,
        sizeBytes: Int64,
        fileSystem: String = "",
        note: String = "",
        isEncrypted: Bool = false,
        isPinned: Bool = false,
        addedAt: Date = Date(),
        lastMountedAt: Date? = nil,
        sha256: String? = nil,
        partitions: [PartitionInfo] = []
    ) {
        self.id = id
        self.path = path
        self.format = format
        self.sizeBytes = sizeBytes
        self.fileSystem = fileSystem.isEmpty ? format.technicalName : fileSystem
        self.note = note
        self.isEncrypted = isEncrypted
        self.isPinned = isPinned
        self.addedAt = addedAt
        self.lastMountedAt = lastMountedAt
        self.sha256 = sha256
        self.partitions = partitions
    }

    public var url: URL { URL(fileURLWithPath: path) }
    public var fileName: String { url.lastPathComponent }
    public var abbreviatedPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
    public var sizeText: String { Formatters.byteString(sizeBytes) }
    public var fileExists: Bool { FileManager.default.fileExists(atPath: path) }
}

/// Mode source lors de la création d'une image disque.
public enum CreateSourceMode: String, CaseIterable, Identifiable, Sendable {
    case files
    case blank
    case volume

    public var id: String { rawValue }
}

/// Système de fichiers cible lors de la création.
public enum ImageFileSystem: String, CaseIterable, Identifiable, Sendable {
    case isoUdf = "ISOUDF"
    case apfs = "APFS"
    case hfsPlus = "HFS+"
    case exFAT = "ExFAT"
    case fat32 = "MS-DOS FAT32"

    public var id: String { rawValue }

    public var hdiutilFS: String {
        switch self {
        case .isoUdf: return "HFS+"
        case .apfs: return "APFS"
        case .hfsPlus: return "HFS+"
        case .exFAT: return "ExFAT"
        case .fat32: return "MS-DOS FAT32"
        }
    }
}

/// Compression pour les images DMG.
public enum ImageCompression: String, CaseIterable, Identifiable, Sendable {
    case none = "UDRO"
    case readWrite = "UDRW"
    case zlib = "UDZO"
    case lzfse = "ULFO"
    case bzip2 = "UDBZ"

    public var id: String { rawValue }
}

/// Chiffrement DMG / Sparse.
public enum ImageEncryption: String, CaseIterable, Identifiable, Sendable {
    case none
    case aes128 = "AES-128"
    case aes256 = "AES-256"

    public var id: String { rawValue }
}

/// Options complètes pour créer une image disque.
public struct CreateImageOptions: Sendable {
    public var sourceMode: CreateSourceMode = .files
    public var sourceURLs: [URL] = []
    public var sourceVolumePath: String = ""
    public var blankSizeMB: Int = 512
    public var destinationURL: URL
    public var outputFormat: CreateOutputFormat = .iso
    public var volumeName: String = "MISO_DISC"
    public var fileSystem: ImageFileSystem = .isoUdf
    public var compression: ImageCompression = .lzfse
    public var encryption: ImageEncryption = .none
    public var password: String = ""
    public var mountAfterCreate: Bool = true
    public var computeSHA256: Bool = true
    public var addToLibrary: Bool = true
    /// Vrai seulement si l'utilisateur a confirmé le remplacement.
    public var replaceExisting: Bool = false

    public init(destinationURL: URL) {
        self.destinationURL = destinationURL
    }
}

/// Opération dans l'écran Convertir & Extraire.
public enum BatchOperation: String, CaseIterable, Identifiable, Sendable {
    case convert
    case extract
    case verify

    public var id: String { rawValue }
}

/// Élément de la file de conversion / extraction.
public struct QueueItem: Identifiable, Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case pending
        case running(Double)
        case done(String)
        case failed(String)
    }

    public let id: UUID
    public let url: URL
    public let format: DiskImageFormat
    public let sizeBytes: Int64
    public var status: Status

    public init(id: UUID = UUID(), url: URL, format: DiskImageFormat, sizeBytes: Int64, status: Status = .pending) {
        self.id = id
        self.url = url
        self.format = format
        self.sizeBytes = sizeBytes
        self.status = status
    }
}

/// État d'un moteur externe détecté.
public struct ExternalEngineInfo: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var subtitle: String
    public var path: String?
    public var builtIn: Bool

    public var isAvailable: Bool { builtIn || path != nil }

    public init(id: String, name: String, subtitle: String, path: String? = nil, builtIn: Bool = false) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.path = path
        self.builtIn = builtIn
    }
}

/// Présence système (Dock / barre de menus).
public enum PresenceMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case both
    case dockOnly
    case menuBarOnly

    public var id: String { rawValue }
}

/// Thème utilisateur (Socle standard).
public enum AppThemeChoice: String, CaseIterable, Codable, Identifiable, Sendable {
    case dark
    case light
    case system

    public var id: String { rawValue }
}

/// Erreurs métier structurées (messages localisés dans L10n).
public enum MISOError: LocalizedError, Sendable {
    case fileNotFound(String)
    case unsupportedFormat(String)
    case missingTool(String, String)
    case commandFailed(String, String)
    case invalidSource(String)
    case passwordRequired
    case decoderError(String)
    case cancelled
    case outputIsSource(String)
    case outputExists(String)
    case outputIsFolder(String)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let p): return L("err.fileNotFound", p)
        case .unsupportedFormat(let e): return L("err.unsupportedFormat", e)
        case .missingTool(let tool, let fmt): return L("err.missingTool", tool, fmt)
        case .commandFailed(_, let detail): return detail.isEmpty ? L("err.commandFailed") : detail
        case .invalidSource(let msg): return msg
        case .passwordRequired: return L("err.passwordRequired")
        case .decoderError(let msg): return msg
        case .cancelled: return L("err.cancelled")
        case .outputIsSource(let n): return L("err.outputIsSource", n)
        case .outputExists(let n): return L("err.outputExists", n)
        case .outputIsFolder(let n): return L("err.outputIsFolder", n)
        }
    }
}

/// Formateurs partagés (tailles, nombres, SHA raccourci).
public enum Formatters {
    public static func byteString(_ bytes: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        return f.string(fromByteCount: max(0, bytes))
    }

    public static func shortSHA(_ sha: String) -> String {
        guard sha.count > 16 else { return sha }
        return "\(sha.prefix(8))…\(sha.suffix(4))"
    }
}
