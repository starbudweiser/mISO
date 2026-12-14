import Foundation

/// Orchestrateur unifié : montage, démontage, inspection, création, conversion et extraction
/// sur tous les formats reconnus par mISO.
public actor MountManager {
    private let cacheDir: URL
    /// Correspondance `originalImagePath -> cachedBackingPath` pour les formats décodés à la volée.
    private var backingMap: [String: String] = [:]

    public init(cacheDir: URL) {
        self.cacheDir = cacheDir
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    public func currentBackingPaths() -> Set<String> {
        Set(backingMap.values)
    }

    public func backingPath(for originalPath: String) -> String? {
        backingMap[originalPath]
    }

    // MARK: - Inspection

    public func inspect(url: URL) async throws -> DiskImageItem {
        let standardized = url.standardizedFileURL
        guard FileManager.default.fileExists(atPath: standardized.path) else {
            throw MISOError.fileNotFound(standardized.path)
        }
        guard let format = DiskImageFormat.detect(url: standardized) else {
            throw MISOError.unsupportedFormat(standardized.pathExtension.uppercased())
        }

        let size = fileOrDirectorySize(standardized)
        var fs = format.technicalName
        var encrypted = false
        var parts: [PartitionInfo] = []
        var note = ""

        switch format.mountBackend {
        case .hdiutilNative:
            let info = await HdiutilEngine.inspect(url: standardized)
            if let desc = info.formatDesc, !desc.isEmpty { fs = desc }
            encrypted = info.encrypted
            parts = info.partitions
        case .opticalDecoderToISO:
            if format == .cue {
                parts = OpticalDecoders.inspectCuePartitions(url: standardized)
                if !parts.isEmpty { note = "\(parts.count) piste(s)" }
            }
        case .qemuImgToRaw:
            let q = await ExternalTools.qemuInspect(url: standardized)
            if let f = q.format { fs = f.uppercased() }
            if let vs = q.virtualSize {
                parts = [PartitionInfo(label: standardized.deletingPathExtension().lastPathComponent, detail: fs, sizeBytes: vs)]
            }
        case .chdmanToISO:
            note = "MAME CHD"
        }

        return DiskImageItem(
            path: standardized.path,
            format: format,
            sizeBytes: size,
            fileSystem: fs,
            note: note,
            isEncrypted: encrypted,
            partitions: parts
        )
    }

    // MARK: - Montage unifié

    public func mount(
        url: URL,
        readOnly: Bool = true,
        password: String? = nil,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> (volume: MountedVolumeInfo, backingPath: String) {
        let standardized = url.standardizedFileURL
        guard FileManager.default.fileExists(atPath: standardized.path) else {
            throw MISOError.fileNotFound(standardized.path)
        }
        guard let format = DiskImageFormat.detect(url: standardized) else {
            throw MISOError.unsupportedFormat(standardized.pathExtension.uppercased())
        }

        switch format.mountBackend {
        case .hdiutilNative:
            let vol = try await HdiutilEngine.attach(url: standardized, readOnly: readOnly, password: password)
            return (vol, standardized.path)

        case .opticalDecoderToISO:
            let cachedISO = cacheFileURL(for: standardized, ext: "iso")
            if !FileManager.default.fileExists(atPath: cachedISO.path) {
                try await decodeOptical(sourceURL: standardized, format: format, outputISOURL: cachedISO, audioDir: nil, progress: progress)
            }
            backingMap[standardized.path] = cachedISO.path
            let vol = try await HdiutilEngine.attach(url: cachedISO, readOnly: true, password: nil)
            return (vol, cachedISO.path)

        case .qemuImgToRaw:
            let cachedRaw = cacheFileURL(for: standardized, ext: "img")
            if !FileManager.default.fileExists(atPath: cachedRaw.path) {
                try await ExternalTools.qemuConvert(sourceURL: standardized, outputURL: cachedRaw, targetFormat: "raw")
            }
            backingMap[standardized.path] = cachedRaw.path
            let vol = try await HdiutilEngine.attach(url: cachedRaw, readOnly: readOnly, password: nil)
            return (vol, cachedRaw.path)

        case .chdmanToISO:
            let tempCue = cacheFileURL(for: standardized, ext: "cue")
            let cachedISO = cacheFileURL(for: standardized, ext: "iso")
            if !FileManager.default.fileExists(atPath: cachedISO.path) {
                try await ExternalTools.chdExtract(sourceURL: standardized, outputCueURL: tempCue)
                _ = try OpticalDecoders.decodeCueOrBinToISO(sourceURL: tempCue, outputISOURL: cachedISO, progress: progress)
                try? FileManager.default.removeItem(at: tempCue)
                try? FileManager.default.removeItem(at: tempCue.deletingPathExtension().appendingPathExtension("bin"))
            }
            backingMap[standardized.path] = cachedISO.path
            let vol = try await HdiutilEngine.attach(url: cachedISO, readOnly: true, password: nil)
            return (vol, cachedISO.path)
        }
    }

    public func unmount(deviceOrMountPoint: String, originalPath: String?) async throws {
        try await HdiutilEngine.detach(target: deviceOrMountPoint, force: false)
        if let originalPath {
            backingMap.removeValue(forKey: originalPath)
        }
    }

    public func refreshMounted() async -> [MountedVolumeInfo] {
        await HdiutilEngine.listMountedImages()
    }

    // MARK: - Création d'image

    public func createImage(
        options: CreateImageOptions,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> DiskImageItem {
        progress?(0.05)

        // Préparation d'un dossier de staging si plusieurs fichiers sources
        var stagingDir: URL?
        defer {
            if let stagingDir { try? FileManager.default.removeItem(at: stagingDir) }
        }

        let sourceFolder: URL?
        switch options.sourceMode {
        case .files:
            guard !options.sourceURLs.isEmpty else {
                throw MISOError.invalidSource(L("err.noSource"))
            }
            if options.sourceURLs.count == 1, isDirectory(options.sourceURLs[0]) {
                sourceFolder = options.sourceURLs[0]
            } else {
                let stage = FileManager.default.temporaryDirectory.appendingPathComponent("miso-stage-\(UUID().uuidString)", isDirectory: true)
                try FileManager.default.createDirectory(at: stage, withIntermediateDirectories: true)
                for src in options.sourceURLs {
                    let dst = stage.appendingPathComponent(src.lastPathComponent)
                    try FileManager.default.copyItem(at: src, to: dst)
                }
                stagingDir = stage
                sourceFolder = stage
            }
        case .blank:
            sourceFolder = nil
        case .volume:
            guard !options.sourceVolumePath.isEmpty else {
                throw MISOError.invalidSource(L("err.noSource"))
            }
            sourceFolder = URL(fileURLWithPath: options.sourceVolumePath)
        }

        progress?(0.2)
        let dest = options.destinationURL
        try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)

        switch options.outputFormat {
        case .iso:
            if let sourceFolder {
                try await HdiutilEngine.makeHybridISO(sourceFolder: sourceFolder, outputURL: dest, volumeName: options.volumeName)
            } else {
                // ISO vierge via dossier vide temporaire
                let empty = FileManager.default.temporaryDirectory.appendingPathComponent("miso-empty-\(UUID().uuidString)", isDirectory: true)
                try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: empty) }
                try await HdiutilEngine.makeHybridISO(sourceFolder: empty, outputURL: dest, volumeName: options.volumeName)
            }

        case .dmg:
            try await HdiutilEngine.createImage(
                sourceFolder: sourceFolder,
                blankSizeMB: sourceFolder == nil ? options.blankSizeMB : nil,
                outputURL: dest,
                volumeName: options.volumeName,
                hdiutilFormat: options.compression.rawValue,
                fileSystem: options.fileSystem.hdiutilFS,
                encryption: options.encryption,
                password: options.password
            )

        case .cdr:
            try await HdiutilEngine.createImage(
                sourceFolder: sourceFolder,
                blankSizeMB: sourceFolder == nil ? options.blankSizeMB : nil,
                outputURL: dest,
                volumeName: options.volumeName,
                hdiutilFormat: "UDTO",
                fileSystem: options.fileSystem.hdiutilFS,
                encryption: .none,
                password: ""
            )

        case .img:
            try await HdiutilEngine.createImage(
                sourceFolder: sourceFolder,
                blankSizeMB: sourceFolder == nil ? options.blankSizeMB : nil,
                outputURL: dest,
                volumeName: options.volumeName,
                hdiutilFormat: "UDTO",
                fileSystem: options.fileSystem.hdiutilFS,
                encryption: .none,
                password: ""
            )

        case .sparse:
            try await HdiutilEngine.createImage(
                sourceFolder: sourceFolder,
                blankSizeMB: sourceFolder == nil ? options.blankSizeMB : nil,
                outputURL: dest,
                volumeName: options.volumeName,
                hdiutilFormat: "UDSP",
                fileSystem: options.fileSystem.hdiutilFS,
                encryption: options.encryption,
                password: options.password
            )

        case .cueBin:
            let tmpISO = FileManager.default.temporaryDirectory.appendingPathComponent("miso-cue-\(UUID().uuidString).iso")
            defer { try? FileManager.default.removeItem(at: tmpISO) }
            if let sourceFolder {
                try await HdiutilEngine.makeHybridISO(sourceFolder: sourceFolder, outputURL: tmpISO, volumeName: options.volumeName)
            } else {
                let empty = FileManager.default.temporaryDirectory.appendingPathComponent("miso-empty-\(UUID().uuidString)", isDirectory: true)
                try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: empty) }
                try await HdiutilEngine.makeHybridISO(sourceFolder: empty, outputURL: tmpISO, volumeName: options.volumeName)
            }
            try OpticalDecoders.createCueBin(fromISO: tmpISO, outputCueURL: dest)
        }

        progress?(0.85)
        var item = try await inspect(url: dest)
        if options.computeSHA256 {
            item.sha256 = try? await HashVerifier.sha256(of: dest)
        }
        progress?(1.0)
        return item
    }

    // MARK: - Conversion & Extraction

    public func convert(
        sourceURL: URL,
        targetFormat: ConvertTargetFormat,
        destinationDir: URL,
        extractAudioTracks: Bool,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> URL {
        let standardized = sourceURL.standardizedFileURL
        guard FileManager.default.fileExists(atPath: standardized.path) else {
            throw MISOError.fileNotFound(standardized.path)
        }
        guard let srcFormat = DiskImageFormat.detect(url: standardized) else {
            throw MISOError.unsupportedFormat(standardized.pathExtension.uppercased())
        }

        try FileManager.default.createDirectory(at: destinationDir, withIntermediateDirectories: true)
        let baseName = standardized.deletingPathExtension().lastPathComponent
        let outputURL = destinationDir.appendingPathComponent("\(baseName).\(targetFormat.fileExtension)")

        // Étape intermédiaire si la source est un format optique propriétaire ou CHD
        var intermediateURL: URL?
        defer {
            if let intermediateURL { try? FileManager.default.removeItem(at: intermediateURL) }
        }

        let workingSource: URL
        switch srcFormat.mountBackend {
        case .opticalDecoderToISO:
            if targetFormat == .iso {
                let audioDir = extractAudioTracks ? destinationDir.appendingPathComponent("\(baseName)-Audio", isDirectory: true) : nil
                try await decodeOptical(sourceURL: standardized, format: srcFormat, outputISOURL: outputURL, audioDir: audioDir, progress: progress)
                return outputURL
            } else {
                let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("miso-conv-\(UUID().uuidString).iso")
                try await decodeOptical(sourceURL: standardized, format: srcFormat, outputISOURL: tmp, audioDir: nil) { p in
                    progress?(p * 0.5)
                }
                intermediateURL = tmp
                workingSource = tmp
            }

        case .chdmanToISO:
            let tmpCue = FileManager.default.temporaryDirectory.appendingPathComponent("miso-chd-\(UUID().uuidString).cue")
            let tmpISO = FileManager.default.temporaryDirectory.appendingPathComponent("miso-chd-\(UUID().uuidString).iso")
            try await ExternalTools.chdExtract(sourceURL: standardized, outputCueURL: tmpCue)
            _ = try OpticalDecoders.decodeCueOrBinToISO(sourceURL: tmpCue, outputISOURL: targetFormat == .iso ? outputURL : tmpISO, progress: progress)
            try? FileManager.default.removeItem(at: tmpCue)
            try? FileManager.default.removeItem(at: tmpCue.deletingPathExtension().appendingPathExtension("bin"))
            if targetFormat == .iso { return outputURL }
            intermediateURL = tmpISO
            workingSource = tmpISO

        case .qemuImgToRaw:
            if targetFormat.requiresQemu || targetFormat == .img {
                try await ExternalTools.qemuConvert(sourceURL: standardized, outputURL: outputURL, targetFormat: targetFormat == .img ? "raw" : targetFormat.rawValue)
                progress?(1.0)
                return outputURL
            } else {
                let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("miso-vm-\(UUID().uuidString).img")
                try await ExternalTools.qemuConvert(sourceURL: standardized, outputURL: tmp, targetFormat: "raw")
                intermediateURL = tmp
                workingSource = tmp
            }

        case .hdiutilNative:
            workingSource = standardized
        }

        // Conversion finale vers la cible
        switch targetFormat {
        case .iso:
            try await HdiutilEngine.convert(sourceURL: workingSource, outputURL: outputURL, hdiutilFormat: "UDTO")
        case .dmg:
            try await HdiutilEngine.convert(sourceURL: workingSource, outputURL: outputURL, hdiutilFormat: "ULFO")
        case .cdr, .img:
            try await HdiutilEngine.convert(sourceURL: workingSource, outputURL: outputURL, hdiutilFormat: "UDTO")
        case .vhd, .qcow2:
            try await ExternalTools.qemuConvert(sourceURL: workingSource, outputURL: outputURL, targetFormat: targetFormat.rawValue)
        }
        progress?(1.0)
        return outputURL
    }

    public func extract(sourceURL: URL, destinationDir: URL) async throws -> URL {
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let targetSubdir = destinationDir.appendingPathComponent(baseName, isDirectory: true)
        let format = DiskImageFormat.detect(url: sourceURL)

        // Si format optique propriétaire, on décode d'abord en ISO temporaire pour que 7zz/bsdtar puisse l'extraire
        if let format, format.mountBackend == .opticalDecoderToISO {
            let tmpISO = FileManager.default.temporaryDirectory.appendingPathComponent("miso-ext-\(UUID().uuidString).iso")
            defer { try? FileManager.default.removeItem(at: tmpISO) }
            try await decodeOptical(sourceURL: sourceURL, format: format, outputISOURL: tmpISO, audioDir: nil, progress: nil)
            try await ExternalTools.extractContents(sourceURL: tmpISO, destinationDir: targetSubdir)
            return targetSubdir
        }

        try await ExternalTools.extractContents(sourceURL: sourceURL, destinationDir: targetSubdir)
        return targetSubdir
    }

    // MARK: - Helpers

    private func decodeOptical(
        sourceURL: URL,
        format: DiskImageFormat,
        outputISOURL: URL,
        audioDir: URL?,
        progress: (@Sendable (Double) -> Void)?
    ) async throws {
        try await Task.detached(priority: .userInitiated) {
            switch format {
            case .cue, .bin:
                _ = try OpticalDecoders.decodeCueOrBinToISO(sourceURL: sourceURL, outputISOURL: outputISOURL, extractAudioTo: audioDir, progress: progress)
            case .mdf, .mds:
                try OpticalDecoders.decodeMDFToISO(sourceURL: sourceURL, outputISOURL: outputISOURL, progress: progress)
            case .nrg:
                try OpticalDecoders.decodeNRGToISO(sourceURL: sourceURL, outputISOURL: outputISOURL, progress: progress)
            case .ccd:
                try OpticalDecoders.decodeCCDToISO(sourceURL: sourceURL, outputISOURL: outputISOURL, progress: progress)
            case .isz:
                try OpticalDecoders.decodeISZToISO(sourceURL: sourceURL, outputISOURL: outputISOURL, progress: progress)
            case .ecm:
                try OpticalDecoders.decodeECMToISO(sourceURL: sourceURL, outputISOURL: outputISOURL, progress: progress)
            default:
                throw MISOError.unsupportedFormat(format.ext.uppercased())
            }
        }.value
    }

    private func cacheFileURL(for sourceURL: URL, ext: String) -> URL {
        let base = sourceURL.deletingPathExtension().lastPathComponent
        let hash = String(abs(sourceURL.path.hashValue), radix: 16)
        return cacheDir.appendingPathComponent("\(base)-\(hash).\(ext)")
    }

    private func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    private func fileOrDirectorySize(_ url: URL) -> Int64 {
        let fm = FileManager.default
        if !isDirectory(url) {
            return (try? fm.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
        }
        guard let en = fm.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let f as URL in en {
            if let sz = (try? f.resourceValues(forKeys: [.fileSizeKey]))?.fileSize {
                total += Int64(sz)
            }
        }
        return total
    }
}
