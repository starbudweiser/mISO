import Compression
import Foundation

/// Piste décrite dans une feuille `.CUE` ou `.CCD`.
public struct OpticalTrack: Hashable, Sendable {
    public let number: Int
    public let mode: String       // MODE1/2352, MODE2/2352, MODE1/2048, AUDIO...
    public let fileName: String
    public let index01Frames: Int // 75 frames = 1 seconde

    public var isAudio: Bool { mode.uppercased() == "AUDIO" }

    public var sectorSize: Int {
        if mode.contains("2352") { return 2352 }
        if mode.contains("2336") { return 2336 }
        if mode.contains("2448") { return 2448 }
        if mode.contains("2048") { return 2048 }
        return isAudio ? 2352 : 2352
    }

    /// Décalage de la charge utile 2048 octets dans un secteur brut.
    public var dataOffset: Int {
        let up = mode.uppercased()
        if up == "MODE1/2048" { return 0 }
        if up == "MODE1/2352" { return 16 }
        if up == "MODE2/2352" { return 24 }
        if up == "MODE2/2336" { return 8 }
        return 16
    }
}

/// Décodeurs et encodeurs binaires en Swift pur (sans dépendance externe) :
/// `.CUE/.BIN`, `.MDF/.MDS`, `.NRG` (v1/v2), `.CCD/.IMG`, `.ISZ`, `.ECM`.
public enum OpticalDecoders {
    /// Motif de synchronisation CD-ROM 12 octets (`00 FF*10 00`).
    private static let cdSyncPattern: [UInt8] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]

    // MARK: - CUE / BIN

    /// Analyse une feuille `.CUE` et retourne ses pistes.
    public static func parseCueSheet(url: URL) throws -> [OpticalTrack] {
        let text: String
        if let utf8 = try? String(contentsOf: url, encoding: .utf8) {
            text = utf8
        } else if let latin = try? String(contentsOf: url, encoding: .isoLatin1) {
            text = latin
        } else {
            throw MISOError.decoderError("Impossible de lire la feuille .CUE : \(url.lastPathComponent)")
        }

        var tracks: [OpticalTrack] = []
        var currentFile = ""
        var currentTrackNum: Int?
        var currentMode = ""
        var currentIndex = 0

        func flushTrack() {
            if let num = currentTrackNum, !currentFile.isEmpty {
                tracks.append(OpticalTrack(number: num, mode: currentMode, fileName: currentFile, index01Frames: currentIndex))
            }
            currentTrackNum = nil
            currentMode = ""
            currentIndex = 0
        }

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            let upper = line.uppercased()

            if upper.hasPrefix("FILE ") {
                flushTrack()
                if let firstQ = line.firstIndex(of: "\""),
                   let lastQ = line.lastIndex(of: "\""),
                   firstQ < lastQ {
                    currentFile = String(line[line.index(after: firstQ)..<lastQ])
                } else {
                    let parts = line.split(separator: " ")
                    if parts.count >= 2 { currentFile = String(parts[1]) }
                }
            } else if upper.hasPrefix("TRACK ") {
                flushTrack()
                let parts = line.split(separator: " ")
                if parts.count >= 3, let n = Int(parts[1]) {
                    currentTrackNum = n
                    currentMode = String(parts[2]).uppercased()
                }
            } else if upper.hasPrefix("INDEX 01 ") {
                let parts = line.split(separator: " ")
                if parts.count >= 3 {
                    currentIndex = parseMSF(String(parts[2]))
                }
            }
        }
        flushTrack()
        return tracks
    }

    private static func parseMSF(_ msf: String) -> Int {
        let comps = msf.split(separator: ":").compactMap { Int($0) }
        guard comps.count == 3 else { return 0 }
        return (comps[0] * 60 + comps[1]) * 75 + comps[2]
    }

    /// Résout le chemin du fichier `.BIN` référencé par un `.CUE`.
    public static func resolveBinURL(cueURL: URL, fileName: String) -> URL {
        let dir = cueURL.deletingLastPathComponent()
        let direct = dir.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: direct.path) { return direct }
        let base = URL(fileURLWithPath: fileName.replacingOccurrences(of: "\\", with: "/")).lastPathComponent
        let sibling = dir.appendingPathComponent(base)
        if FileManager.default.fileExists(atPath: sibling.path) { return sibling }
        // Recherche insensible à la casse dans le même dossier
        if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            if let match = files.first(where: { $0.lastPathComponent.caseInsensitiveCompare(base) == .orderedSame }) {
                return match
            }
        }
        return cueURL.deletingPathExtension().appendingPathExtension("bin")
    }

    /// Inspecte les pistes d'un `.CUE` pour l'inspecteur.
    public static func inspectCuePartitions(url: URL) -> [PartitionInfo] {
        guard let tracks = try? parseCueSheet(url: url), !tracks.isEmpty else { return [] }
        return tracks.map { track in
            let label = String(format: "Track %02d — %@", track.number, track.isAudio ? "Audio CDDA" : "Data")
            let detail = track.isAudio ? "PCM 44.1 kHz · \(track.fileName)" : "\(track.mode) · \(track.fileName)"
            return PartitionInfo(label: label, detail: detail)
        }
    }

    /// Convertit un `.CUE` (ou `.BIN` seul) en `.ISO` (piste de données) et extrait optionnellement les pistes audio en `.WAV`.
    public static func decodeCueOrBinToISO(
        sourceURL: URL,
        outputISOURL: URL,
        extractAudioTo audioDir: URL? = nil,
        progress: (@Sendable (Double) -> Void)? = nil
    ) throws -> [URL] {
        let ext = sourceURL.pathExtension.lowercased()
        if ext == "bin" {
            let siblingCue = sourceURL.deletingPathExtension().appendingPathExtension("cue")
            if FileManager.default.fileExists(atPath: siblingCue.path) {
                return try decodeCueOrBinToISO(sourceURL: siblingCue, outputISOURL: outputISOURL, extractAudioTo: audioDir, progress: progress)
            }
            try stripRawSectorsToISO(inputURL: sourceURL, outputISOURL: outputISOURL, startByte: 0, endByte: nil, forcedSectorSize: nil, forcedDataOffset: nil, progress: progress)
            return [outputISOURL]
        }

        let tracks = try parseCueSheet(url: sourceURL)
        guard !tracks.isEmpty else {
            throw MISOError.decoderError("Aucune piste valide trouvée dans \(sourceURL.lastPathComponent).")
        }

        var produced: [URL] = []

        // Extraction de la piste de données principale en .ISO
        if let dataIndex = tracks.firstIndex(where: { !$0.isAudio }) {
            let track = tracks[dataIndex]
            let binURL = resolveBinURL(cueURL: sourceURL, fileName: track.fileName)
            guard FileManager.default.fileExists(atPath: binURL.path) else {
                throw MISOError.fileNotFound(binURL.path)
            }

            let startByte = Int64(track.index01Frames) * Int64(track.sectorSize)
            var endByte: Int64? = nil
            if dataIndex + 1 < tracks.count, tracks[dataIndex + 1].fileName == track.fileName {
                endByte = Int64(tracks[dataIndex + 1].index01Frames) * Int64(track.sectorSize)
            }

            try stripRawSectorsToISO(
                inputURL: binURL,
                outputISOURL: outputISOURL,
                startByte: startByte,
                endByte: endByte,
                forcedSectorSize: track.sectorSize,
                forcedDataOffset: track.dataOffset,
                progress: progress
            )
            produced.append(outputISOURL)
        }

        // Extraction facultative des pistes audio CDDA en WAV 44.1 kHz 16-bit stéréo
        if let audioDir {
            try FileManager.default.createDirectory(at: audioDir, withIntermediateDirectories: true)
            for (idx, track) in tracks.enumerated() where track.isAudio {
                let binURL = resolveBinURL(cueURL: sourceURL, fileName: track.fileName)
                guard FileManager.default.fileExists(atPath: binURL.path) else { continue }
                let fileSize = (try? FileManager.default.attributesOfItem(atPath: binURL.path)[.size] as? Int64) ?? 0
                let startByte = Int64(track.index01Frames) * 2352
                let endByte: Int64
                if idx + 1 < tracks.count, tracks[idx + 1].fileName == track.fileName {
                    endByte = Int64(tracks[idx + 1].index01Frames) * 2352
                } else {
                    endByte = fileSize
                }
                guard endByte > startByte else { continue }
                let baseName = sourceURL.deletingPathExtension().lastPathComponent
                let wavURL = audioDir.appendingPathComponent(String(format: "%@-Track%02d.wav", baseName, track.number))
                try extractCDDAToWAV(binURL: binURL, startByte: startByte, byteCount: endByte - startByte, outputWAV: wavURL)
                produced.append(wavURL)
            }
        }

        guard !produced.isEmpty else {
            throw MISOError.decoderError("Aucune piste de données montable trouvée dans \(sourceURL.lastPathComponent).")
        }
        return produced
    }

    /// Crée une paire `.CUE` + `.BIN` (MODE1/2048) à partir d'un fichier `.ISO`.
    public static func createCueBin(fromISO isoURL: URL, outputCueURL: URL) throws {
        let binURL = outputCueURL.deletingPathExtension().appendingPathExtension("bin")
        try? FileManager.default.removeItem(at: binURL)
        try? FileManager.default.removeItem(at: outputCueURL)
        try FileManager.default.copyItem(at: isoURL, to: binURL)

        let cueContent = """
        FILE "\(binURL.lastPathComponent)" BINARY
          TRACK 01 MODE1/2048
            INDEX 01 00:00:00
        """
        try cueContent.write(to: outputCueURL, atomically: true, encoding: .utf8)
    }

    // MARK: - MDF / MDS (Alcohol 120%)

    public static func decodeMDFToISO(
        sourceURL: URL,
        outputISOURL: URL,
        progress: (@Sendable (Double) -> Void)? = nil
    ) throws {
        let mdfURL: URL
        if sourceURL.pathExtension.lowercased() == "mds" {
            mdfURL = sourceURL.deletingPathExtension().appendingPathExtension("mdf")
        } else {
            mdfURL = sourceURL
        }
        guard FileManager.default.fileExists(atPath: mdfURL.path) else {
            throw MISOError.fileNotFound(mdfURL.path)
        }
        try stripRawSectorsToISO(inputURL: mdfURL, outputISOURL: outputISOURL, startByte: 0, endByte: nil, forcedSectorSize: nil, forcedDataOffset: nil, progress: progress)
    }

    // MARK: - CCD / IMG (CloneCD)

    public static func decodeCCDToISO(
        sourceURL: URL,
        outputISOURL: URL,
        progress: (@Sendable (Double) -> Void)? = nil
    ) throws {
        let imgURL: URL
        if sourceURL.pathExtension.lowercased() == "ccd" {
            imgURL = sourceURL.deletingPathExtension().appendingPathExtension("img")
        } else {
            imgURL = sourceURL
        }
        guard FileManager.default.fileExists(atPath: imgURL.path) else {
            throw MISOError.fileNotFound(imgURL.path)
        }
        try stripRawSectorsToISO(inputURL: imgURL, outputISOURL: outputISOURL, startByte: 0, endByte: nil, forcedSectorSize: nil, forcedDataOffset: nil, progress: progress)
    }

    // MARK: - NRG (Nero Burning ROM v1 & v2)

    public static func decodeNRGToISO(
        sourceURL: URL,
        outputISOURL: URL,
        progress: (@Sendable (Double) -> Void)? = nil
    ) throws {
        let fh = try FileHandle(forReadingFrom: sourceURL)
        defer { try? fh.close() }
        let fileSize = try fh.seekToEnd()
        guard fileSize > 307_200 else {
            throw MISOError.decoderError("Fichier .NRG invalide ou trop court.")
        }

        // Recherche du pied de page NER5 (v2 : 12 octets) ou NERO (v1 : 8 octets)
        var dataEnd: UInt64 = fileSize
        var dataStart: UInt64 = 307_200 // En-tête DAO classique Nero (150 * 2048)

        if fileSize >= 12 {
            try fh.seek(toOffset: fileSize - 12)
            let tail12 = try fh.read(upToCount: 12) ?? Data()
            if tail12.starts(with: Array("NER5".utf8)) {
                let footerOffset = tail12.subdata(in: 4..<12).withUnsafeBytes { ptr in
                    UInt64(bigEndian: ptr.load(as: UInt64.self))
                }
                if footerOffset < fileSize {
                    dataEnd = footerOffset
                }
            } else if tail12.suffix(8).starts(with: Array("NERO".utf8)) {
                let tail8 = tail12.suffix(8)
                let footerOffset = Data(tail8.dropFirst(4)).withUnsafeBytes { ptr in
                    UInt64(UInt32(bigEndian: ptr.load(as: UInt32.self)))
                }
                if footerOffset < fileSize {
                    dataEnd = footerOffset
                }
            }
        }

        // Vérifie si "CD001" se trouve directement à 0x8001 (image TAO sans en-tête de 307 200 octets)
        if fileSize > 0x8006 {
            try fh.seek(toOffset: 0x8001)
            if let sig = try fh.read(upToCount: 5), sig == Data("CD001".utf8) {
                dataStart = 0
            }
        }

        guard dataEnd > dataStart else {
            throw MISOError.decoderError("Impossible de localiser la piste ISO dans \(sourceURL.lastPathComponent).")
        }

        try copySlice(from: fh, start: dataStart, length: dataEnd - dataStart, to: outputISOURL, progress: progress)
    }

    // MARK: - ECM (Error Code Modeler — Neill Corlett un-ECM)

    public static func decodeECMToISO(
        sourceURL: URL,
        outputISOURL: URL,
        progress: (@Sendable (Double) -> Void)? = nil
    ) throws {
        let tempRaw = outputISOURL.deletingLastPathComponent().appendingPathComponent(".ecm-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: tempRaw) }

        let input = try Data(contentsOf: sourceURL, options: .mappedIfSafe)
        guard input.count >= 4, input[0] == 0x45, input[1] == 0x43, input[2] == 0x4D, input[3] == 0x00 else {
            throw MISOError.decoderError("En-tête .ECM invalide.")
        }

        FileManager.default.createFile(atPath: tempRaw.path, contents: nil)
        let out = try FileHandle(forWritingTo: tempRaw)
        defer { try? out.close() }

        var idx = 4
        let total = input.count
        while idx < total {
            var c = Int(input[idx]); idx += 1
            let type = c & 3
            var num = (c >> 2) & 0x1F
            var bits = 5
            while (c & 0x80) != 0 {
                guard idx < total else { break }
                c = Int(input[idx]); idx += 1
                num |= (c & 0x7F) << bits
                bits += 7
            }
            if num == 0xFFFF_FFFF { break }
            num += 1

            if type == 0 {
                let end = min(idx + num, total)
                out.write(input[idx..<end])
                idx = end
            } else {
                // Reconstruit des secteurs 2352 octets (sync + 3 octets adresse + mode + payload)
                for _ in 0..<num {
                    var sector = Data(count: 2352)
                    if type == 1 {
                        guard idx + 2051 <= total else { throw MISOError.decoderError("Flux ECM tronqué (type 1).") }
                        sector.replaceSubrange(0..<12, with: cdSyncPattern)
                        sector.replaceSubrange(12..<15, with: input[idx..<(idx + 3)]); idx += 3
                        sector[15] = 0x01
                        sector.replaceSubrange(16..<2064, with: input[idx..<(idx + 2048)]); idx += 2048
                    } else if type == 2 {
                        guard idx + 2052 <= total else { throw MISOError.decoderError("Flux ECM tronqué (type 2).") }
                        sector.replaceSubrange(0..<12, with: cdSyncPattern)
                        sector[15] = 0x02
                        sector.replaceSubrange(16..<20, with: input[idx..<(idx + 4)])
                        sector.replaceSubrange(20..<24, with: input[idx..<(idx + 4)]); idx += 4
                        sector.replaceSubrange(24..<2072, with: input[idx..<(idx + 2048)]); idx += 2048
                    } else {
                        guard idx + 2328 <= total else { throw MISOError.decoderError("Flux ECM tronqué (type 3).") }
                        sector.replaceSubrange(0..<12, with: cdSyncPattern)
                        sector[15] = 0x02
                        sector.replaceSubrange(16..<20, with: input[idx..<(idx + 4)])
                        sector.replaceSubrange(20..<24, with: input[idx..<(idx + 4)]); idx += 4
                        sector.replaceSubrange(24..<2348, with: input[idx..<(idx + 2324)]); idx += 2324
                    }
                    out.write(sector)
                }
            }
            progress?(Double(idx) / Double(max(1, total)) * 0.7)
        }

        try out.close()
        try stripRawSectorsToISO(inputURL: tempRaw, outputISOURL: outputISOURL, startByte: 0, endByte: nil, forcedSectorSize: nil, forcedDataOffset: nil) { p in
            progress?(0.7 + p * 0.3)
        }
    }

    // MARK: - ISZ (Compressed ISO)

    public static func decodeISZToISO(
        sourceURL: URL,
        outputISOURL: URL,
        progress: (@Sendable (Double) -> Void)? = nil
    ) throws {
        let fh = try FileHandle(forReadingFrom: sourceURL)
        defer { try? fh.close() }
        guard let header = try fh.read(upToCount: 64), header.count == 64, header.starts(with: Array("IsZ!".utf8)) else {
            throw MISOError.decoderError("En-tête .ISZ invalide.")
        }

        let flags = header[4]
        let isEncrypted = (flags & 0x01) != 0
        if isEncrypted {
            throw MISOError.decoderError("Les fichiers .ISZ chiffrés ne sont pas pris en charge en décodage direct.")
        }

        let sectSize = Int(readUInt32LE(header, at: 16))
        let totalSectors = Int(readUInt32LE(header, at: 12))
        let chunkSize = Int(readUInt32LE(header, at: 24))
        let chunkCount = Int(readUInt32LE(header, at: 28))
        let dataOffset = UInt64(readUInt32LE(header, at: 40))
        let chunkTableOffset = UInt64(readUInt32LE(header, at: 44))

        guard chunkSize > 0, chunkCount > 0 else {
            throw MISOError.decoderError("Table de blocs .ISZ invalide.")
        }

        try fh.seek(toOffset: chunkTableOffset)
        guard let tableData = try fh.read(upToCount: chunkCount * 4), tableData.count == chunkCount * 4 else {
            throw MISOError.decoderError("Table de blocs .ISZ tronquée.")
        }

        try? FileManager.default.removeItem(at: outputISOURL)
        FileManager.default.createFile(atPath: outputISOURL.path, contents: nil)
        let out = try FileHandle(forWritingTo: outputISOURL)
        defer { try? out.close() }

        try fh.seek(toOffset: dataOffset)
        let zeroChunk = Data(count: chunkSize)
        var dstBuffer = [UInt8](repeating: 0, count: chunkSize)

        for i in 0..<chunkCount {
            let entry = readUInt32LE(tableData, at: i * 4)
            let kind = (entry >> 30) & 0x3
            let len = Int(entry & 0x3FFF_FFFF)

            switch kind {
            case 0: // Bloc nul
                out.write(zeroChunk)
            case 1: // Bloc brut
                let raw = try fh.read(upToCount: len) ?? Data()
                out.write(raw)
            case 2: // Zlib (raw deflate après 2 octets d'en-tête zlib)
                let comp = try fh.read(upToCount: len) ?? Data()
                let payload = comp.count > 2 ? comp.dropFirst(2) : comp
                let decodedSize: Int = payload.withUnsafeBytes { srcPtr in
                    guard let base = srcPtr.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return 0 }
                    return compression_decode_buffer(&dstBuffer, chunkSize, base, payload.count, nil, COMPRESSION_ZLIB)
                }
                guard decodedSize > 0 else {
                    throw MISOError.decoderError("Échec de décompression Zlib sur le bloc \(i) de .ISZ.")
                }
                out.write(Data(bytes: dstBuffer, count: decodedSize))
            default:
                throw MISOError.decoderError("Algorithme de compression .ISZ non pris en charge (type \(kind)).")
            }
            progress?(Double(i + 1) / Double(chunkCount))
        }

        if totalSectors > 0, sectSize > 0 {
            let expected = UInt64(totalSectors) * UInt64(sectSize)
            try? out.truncate(atOffset: expected)
        }
    }

    // MARK: - Extraction générique de secteurs bruts (2352 / 2448 / 2336 / 2048 -> 2048)

    public static func stripRawSectorsToISO(
        inputURL: URL,
        outputISOURL: URL,
        startByte: Int64,
        endByte: Int64?,
        forcedSectorSize: Int?,
        forcedDataOffset: Int?,
        progress: (@Sendable (Double) -> Void)? = nil
    ) throws {
        let fh = try FileHandle(forReadingFrom: inputURL)
        defer { try? fh.close() }
        let fileSize = Int64(try fh.seekToEnd())
        let limit = min(endByte ?? fileSize, fileSize)
        guard limit > startByte else {
            throw MISOError.decoderError("Plage de données vide dans \(inputURL.lastPathComponent).")
        }

        // Auto-détection de géométrie si non imposée
        var sectorSize = forcedSectorSize ?? 2048
        var dataOffset = forcedDataOffset ?? 0

        if forcedSectorSize == nil {
            try fh.seek(toOffset: UInt64(startByte))
            let probe = try fh.read(upToCount: 4920) ?? Data()
            if probe.count >= 24 && probe.starts(with: cdSyncPattern) {
                let modeByte = probe[15]
                if probe.count >= 2460 && probe[2448..<(2448 + 12)].elementsEqual(cdSyncPattern) {
                    sectorSize = 2448
                } else {
                    sectorSize = 2352
                }
                dataOffset = (modeByte == 0x02) ? 24 : 16
            } else {
                // Vérifie ISO 9660 direct à +0x8001
                sectorSize = 2048
                dataOffset = 0
            }
        }

        if sectorSize == 2048 && dataOffset == 0 {
            try copySlice(from: fh, start: UInt64(startByte), length: UInt64(limit - startByte), to: outputISOURL, progress: progress)
            return
        }

        try? FileManager.default.removeItem(at: outputISOURL)
        FileManager.default.createFile(atPath: outputISOURL.path, contents: nil)
        let out = try FileHandle(forWritingTo: outputISOURL)
        defer { try? out.close() }

        try fh.seek(toOffset: UInt64(startByte))
        let totalSectors = Int((limit - startByte) / Int64(sectorSize))
        let batchSectors = 256
        var processedSectors = 0
        var outChunk = Data(capacity: batchSectors * 2048)

        while processedSectors < totalSectors {
            let count = min(batchSectors, totalSectors - processedSectors)
            let bytesToRead = count * sectorSize
            guard let buf = try fh.read(upToCount: bytesToRead), !buf.isEmpty else { break }
            let actualSectors = buf.count / sectorSize
            outChunk.removeAll(keepingCapacity: true)
            for s in 0..<actualSectors {
                let base = s * sectorSize + dataOffset
                if base + 2048 <= buf.count {
                    outChunk.append(buf[base..<(base + 2048)])
                }
            }
            out.write(outChunk)
            processedSectors += actualSectors
            if totalSectors > 0 {
                progress?(Double(processedSectors) / Double(totalSectors))
            }
        }
    }

    private static func copySlice(
        from fh: FileHandle,
        start: UInt64,
        length: UInt64,
        to outputURL: URL,
        progress: (@Sendable (Double) -> Void)? = nil
    ) throws {
        try? FileManager.default.removeItem(at: outputURL)
        FileManager.default.createFile(atPath: outputURL.path, contents: nil)
        let out = try FileHandle(forWritingTo: outputURL)
        defer { try? out.close() }

        try fh.seek(toOffset: start)
        var remaining = length
        let chunkMax = 1 << 20 // 1 Mo
        while remaining > 0 {
            let n = Int(min(UInt64(chunkMax), remaining))
            guard let chunk = try fh.read(upToCount: n), !chunk.isEmpty else { break }
            out.write(chunk)
            remaining -= UInt64(chunk.count)
            progress?(Double(length - remaining) / Double(max(1, length)))
        }
    }

    private static func extractCDDAToWAV(binURL: URL, startByte: Int64, byteCount: Int64, outputWAV: URL) throws {
        let fh = try FileHandle(forReadingFrom: binURL)
        defer { try? fh.close() }
        try fh.seek(toOffset: UInt64(startByte))

        try? FileManager.default.removeItem(at: outputWAV)
        FileManager.default.createFile(atPath: outputWAV.path, contents: nil)
        let out = try FileHandle(forWritingTo: outputWAV)
        defer { try? out.close() }

        // En-tête RIFF WAV PCM 44.1 kHz, 16 bits, 2 canaux
        let dataSize = UInt32(min(byteCount, Int64(UInt32.max - 44)))
        var header = Data()
        header.append("RIFF".data(using: .ascii)!)
        header.append(littleEndianBytes(dataSize + 36))
        header.append("WAVE".data(using: .ascii)!)
        header.append("fmt ".data(using: .ascii)!)
        header.append(littleEndianBytes(UInt32(16)))     // PCM subchunk size
        header.append(littleEndianBytes(UInt16(1)))      // PCM format
        header.append(littleEndianBytes(UInt16(2)))      // Stereo
        header.append(littleEndianBytes(UInt32(44100)))  // Sample rate
        header.append(littleEndianBytes(UInt32(176400))) // Byte rate
        header.append(littleEndianBytes(UInt16(4)))      // Block align
        header.append(littleEndianBytes(UInt16(16)))     // Bits per sample
        header.append("data".data(using: .ascii)!)
        header.append(littleEndianBytes(dataSize))
        out.write(header)

        var remaining = Int64(dataSize)
        while remaining > 0 {
            let n = Int(min(Int64(1 << 20), remaining))
            guard let chunk = try fh.read(upToCount: n), !chunk.isEmpty else { break }
            out.write(chunk)
            remaining -= Int64(chunk.count)
        }
    }

    private static func littleEndianBytes<T: FixedWidthInteger>(_ value: T) -> Data {
        var v = value.littleEndian
        return Data(bytes: &v, count: MemoryLayout<T>.size)
    }

    private static func readUInt32LE(_ data: Data, at offset: Int) -> UInt32 {
        let b0 = UInt32(data[offset])
        let b1 = UInt32(data[offset + 1]) << 8
        let b2 = UInt32(data[offset + 2]) << 16
        let b3 = UInt32(data[offset + 3]) << 24
        return b0 | b1 | b2 | b3
    }
}
