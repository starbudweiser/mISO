import Foundation
import mISOCore
import XCTest

final class FormatAndDecoderTests: XCTestCase {
    private var tmpDir: URL!

    override func setUpWithError() throws {
        tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("miso-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tmpDir { try? FileManager.default.removeItem(at: tmpDir) }
    }

    func testFormatDetectionByExtensionAndMagicBytes() throws {
        XCTAssertEqual(DiskImageFormat.detect(url: tmpDir.appendingPathComponent("test.iso")), .iso)
        XCTAssertEqual(DiskImageFormat.detect(url: tmpDir.appendingPathComponent("disc.CUE")), .cue)
        XCTAssertEqual(DiskImageFormat.detect(url: tmpDir.appendingPathComponent("vm.qcow2")), .qcow2)
        XCTAssertEqual(DiskImageFormat.detect(url: tmpDir.appendingPathComponent("retro.chd")), .chd)

        // Détection par octets magiques sans extension
        let qcowFile = tmpDir.appendingPathComponent("unknown_qcow")
        try Data([0x51, 0x46, 0x49, 0xFB, 0x00, 0x00, 0x00, 0x03]).write(to: qcowFile)
        XCTAssertEqual(DiskImageFormat.detect(url: qcowFile), .qcow2)

        let ecmFile = tmpDir.appendingPathComponent("unknown_ecm")
        try Data([0x45, 0x43, 0x4D, 0x00, 0x00, 0x00, 0x00, 0x00]).write(to: ecmFile)
        XCTAssertEqual(DiskImageFormat.detect(url: ecmFile), .ecm)
    }

    func testCueSheetParsingAndMode1SectorStripping() throws {
        // Construit 2 secteurs bruts MODE1/2352 (12 sync + 4 header + 2048 payload + 288 ECC)
        let sync: [UInt8] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]
        var binData = Data()
        var expectedISO = Data()
        for sectorIndex in 0..<2 {
            var sector = Data(count: 2352)
            sector.replaceSubrange(0..<12, with: sync)
            sector[15] = 0x01 // Mode 1
            let payload = Data(repeating: UInt8(0x41 + sectorIndex), count: 2048)
            sector.replaceSubrange(16..<2064, with: payload)
            binData.append(sector)
            expectedISO.append(payload)
        }

        let binURL = tmpDir.appendingPathComponent("game.bin")
        let cueURL = tmpDir.appendingPathComponent("game.cue")
        try binData.write(to: binURL)
        try """
        FILE "game.bin" BINARY
          TRACK 01 MODE1/2352
            INDEX 01 00:00:00
        """.write(to: cueURL, atomically: true, encoding: .utf8)

        let tracks = try OpticalDecoders.parseCueSheet(url: cueURL)
        XCTAssertEqual(tracks.count, 1)
        XCTAssertEqual(tracks[0].sectorSize, 2352)
        XCTAssertEqual(tracks[0].dataOffset, 16)

        let outISO = tmpDir.appendingPathComponent("game.iso")
        let produced = try OpticalDecoders.decodeCueOrBinToISO(sourceURL: cueURL, outputISOURL: outISO)
        XCTAssertEqual(produced, [outISO])
        XCTAssertEqual(try Data(contentsOf: outISO), expectedISO)
    }

    func testNRGv2FooterStripping() throws {
        // 307 200 octets d'en-tête DAO + 4096 octets de données ISO + pied NER5 (12 octets)
        let daoHeader = Data(count: 307_200)
        let isoPayload = Data(repeating: 0x5A, count: 4096)
        let footerOffset = UInt64(daoHeader.count + isoPayload.count)
        var footer = Data("NER5".utf8)
        var offsetBE = footerOffset.bigEndian
        footer.append(Data(bytes: &offsetBE, count: 8))

        var nrg = Data()
        nrg.append(daoHeader)
        nrg.append(isoPayload)
        nrg.append(footer)

        let nrgURL = tmpDir.appendingPathComponent("disc.nrg")
        let isoURL = tmpDir.appendingPathComponent("disc.iso")
        try nrg.write(to: nrgURL)

        try OpticalDecoders.decodeNRGToISO(sourceURL: nrgURL, outputISOURL: isoURL)
        XCTAssertEqual(try Data(contentsOf: isoURL), isoPayload)
    }

    func testCreateAndVerifyISOWithHdiutil() async throws {
        let srcFolder = tmpDir.appendingPathComponent("sample-folder", isDirectory: true)
        try FileManager.default.createDirectory(at: srcFolder, withIntermediateDirectories: true)
        try Data("Bonjour mISO".utf8).write(to: srcFolder.appendingPathComponent("hello.txt"))

        let isoURL = tmpDir.appendingPathComponent("sample.iso")
        let manager = MountManager(cacheDir: tmpDir.appendingPathComponent("cache", isDirectory: true))

        var opts = CreateImageOptions(destinationURL: isoURL)
        opts.sourceMode = .files
        opts.sourceURLs = [srcFolder]
        opts.outputFormat = .iso
        opts.volumeName = "MISO_TEST"
        opts.computeSHA256 = true

        let created = try await manager.createImage(options: opts)
        XCTAssertTrue(FileManager.default.fileExists(atPath: isoURL.path))
        XCTAssertEqual(created.format, .iso)
        XCTAssertNotNil(created.sha256)
        XCTAssertEqual(created.sha256?.count, 64)

        // Vérifie la création d'un CUE/BIN à partir de cet ISO
        let cueURL = tmpDir.appendingPathComponent("sample.cue")
        try OpticalDecoders.createCueBin(fromISO: isoURL, outputCueURL: cueURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: cueURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: tmpDir.appendingPathComponent("sample.bin").path))
    }
}
