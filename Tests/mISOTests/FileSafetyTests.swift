import Foundation
import mISOCore
import XCTest

/// Aucune opération ne doit détruire sa source ni écraser un fichier sans confirmation.
final class FileSafetyTests: XCTestCase {
    private var tmp: URL!
    private var manager: MountManager!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        tmp = fm.temporaryDirectory.appendingPathComponent("miso-safety-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        manager = MountManager(cacheDir: tmp.appendingPathComponent("cache", isDirectory: true))
    }

    override func tearDownWithError() throws {
        if let tmp { try? fm.removeItem(at: tmp) }
    }

    private func file(_ name: String, _ content: String = "contenu") throws -> URL {
        let url = tmp.appendingPathComponent(name)
        try Data(content.utf8).write(to: url)
        return url
    }

    private func makeISO(_ name: String) async throws -> URL {
        let folder = tmp.appendingPathComponent("src-\(name.replacingOccurrences(of: ".", with: "_"))", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("Bonjour".utf8).write(to: folder.appendingPathComponent("hello.txt"))
        var opts = CreateImageOptions(destinationURL: tmp.appendingPathComponent(name))
        opts.sourceURLs = [folder]
        opts.computeSHA256 = false
        _ = try await manager.createImage(options: opts)
        return opts.destinationURL
    }

    private func leftovers() throws -> [String] {
        try fm.contentsOfDirectory(atPath: tmp.path).filter { $0.hasPrefix(".miso-tmp") }
    }

    func testConvertToSameFormatInSameFolderKeepsSource() async throws {
        for (name, target) in [("a.iso", ConvertTargetFormat.iso), ("B.ISO", .iso), ("c.img", .img)] {
            var source = try await makeISO("seed-\(name).iso")
            let renamed = tmp.appendingPathComponent(name)
            try fm.moveItem(at: source, to: renamed)
            source = renamed
            let before = try Data(contentsOf: source)

            let output = try await manager.convert(sourceURL: source, targetFormat: target, destinationDir: tmp, extractAudioTracks: false)

            XCTAssertEqual(try Data(contentsOf: source), before, name)
            XCTAssertFalse(FileSafety.isSameFile(source, output), name)
            XCTAssertTrue(output.lastPathComponent.contains(" 2."), output.lastPathComponent)
            XCTAssertTrue(fm.fileExists(atPath: output.path))
        }
        XCTAssertEqual(try leftovers(), [])
    }

    func testConvertNeverOverwritesOtherFileNorFollowsLink() async throws {
        let source = try await makeISO("d.iso")
        let before = try Data(contentsOf: source)
        // d.dmg existe déjà sous forme de lien vers la source.
        let link = tmp.appendingPathComponent("d.dmg")
        try fm.createSymbolicLink(at: link, withDestinationURL: source)

        let output = try await manager.convert(sourceURL: source, targetFormat: .dmg, destinationDir: tmp, extractAudioTracks: false)

        XCTAssertEqual(output.lastPathComponent, "d 2.dmg")
        XCTAssertEqual(try Data(contentsOf: source), before)
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: link.path), source.path)
    }

    func testFailedConversionLeavesNothingBehind() async throws {
        let source = try file("broken.dmg", "pas une image")
        let existing = try file("broken.iso", "ancien")
        do {
            _ = try await manager.convert(sourceURL: source, targetFormat: .iso, destinationDir: tmp, extractAudioTracks: false)
            XCTFail("La conversion aurait dû échouer")
        } catch {}
        XCTAssertEqual(try String(contentsOf: source, encoding: .utf8), "pas une image")
        XCTAssertEqual(try String(contentsOf: existing, encoding: .utf8), "ancien")
        XCTAssertFalse(fm.fileExists(atPath: tmp.appendingPathComponent("broken 2.iso").path))
        XCTAssertEqual(try leftovers(), [])
    }

    func testCreateRefusesSourceAsDestinationEvenWhenReplaceIsConfirmed() async throws {
        let source = try file("data.iso", "original")
        let hard = tmp.appendingPathComponent("hard.iso")
        try fm.linkItem(at: source, to: hard)
        let soft = tmp.appendingPathComponent("soft.iso")
        try fm.createSymbolicLink(at: soft, withDestinationURL: source)
        let folder = tmp.appendingPathComponent("folder", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let inside = folder.appendingPathComponent("out.iso")
        let linkedFolder = tmp.appendingPathComponent("linked")
        try fm.createSymbolicLink(at: linkedFolder, withDestinationURL: folder)

        var cases: [(URL, URL)] = [
            (source, source), (source, hard), (source, soft),
            (folder, inside), (folder, linkedFolder.appendingPathComponent("out.iso"))
        ]
        // La casse ne compte que sur un volume qui l'ignore.
        let upper = tmp.appendingPathComponent("DATA.ISO")
        if fm.fileExists(atPath: upper.path) { cases.append((source, upper)) }

        for (input, destination) in cases {
            var opts = CreateImageOptions(destinationURL: destination)
            opts.sourceURLs = [input]
            opts.replaceExisting = true
            do {
                _ = try await manager.createImage(options: opts)
                XCTFail("Destination acceptée : \(destination.path)")
            } catch MISOError.outputIsSource {
            } catch {
                XCTFail("\(destination.lastPathComponent) : \(error)")
            }
        }
        XCTAssertEqual(try String(contentsOf: source, encoding: .utf8), "original")
        XCTAssertEqual(try leftovers(), [])
    }

    func testCreateProtectsCueCompanionsAndAsksBeforeReplacing() async throws {
        let bin = try file("game.bin", "pistes")
        let cue = try file("game.cue", "FILE \"game.bin\" BINARY\n  TRACK 01 MODE1/2048\n    INDEX 01 00:00:00\n")
        var opts = CreateImageOptions(destinationURL: cue)
        opts.sourceURLs = [bin]
        opts.outputFormat = .cueBin
        opts.replaceExisting = true
        do {
            _ = try await manager.createImage(options: opts)
            XCTFail("La paire source a été acceptée")
        } catch MISOError.outputIsSource {}
        XCTAssertEqual(try String(contentsOf: bin, encoding: .utf8), "pistes")

        let other = try file("other.iso", "ancien")
        opts = CreateImageOptions(destinationURL: other)
        opts.sourceURLs = [bin]
        do {
            _ = try await manager.createImage(options: opts)
            XCTFail("Écrasement sans confirmation")
        } catch MISOError.outputExists {}
        XCTAssertEqual(try String(contentsOf: other, encoding: .utf8), "ancien")

        opts.replaceExisting = true
        _ = try await manager.createImage(options: opts)
        XCTAssertNotEqual(try Data(contentsOf: other), Data("ancien".utf8))
        XCTAssertEqual(try leftovers(), [])
    }

    func testFailedReplacementKeepsPreviousFile() async throws {
        let previous = try file("keep.dmg", "ancien")
        var opts = CreateImageOptions(destinationURL: previous)
        opts.sourceURLs = [tmp.appendingPathComponent("absent")]
        opts.outputFormat = .dmg
        opts.replaceExisting = true
        do {
            _ = try await manager.createImage(options: opts)
            XCTFail("La création aurait dû échouer")
        } catch {}
        XCTAssertEqual(try String(contentsOf: previous, encoding: .utf8), "ancien")
        XCTAssertEqual(try leftovers(), [])
    }

    func testExtractionUsesFreshFolder() async throws {
        // Fichier sans extension : le dossier de sortie aurait le nom de la source.
        let iso = try await makeISO("tmp.iso")
        let source = tmp.appendingPathComponent("disque")
        try fm.moveItem(at: iso, to: source)
        let before = try Data(contentsOf: source)

        let first = try await manager.extract(sourceURL: source, destinationDir: tmp)
        let edited = first.appendingPathComponent("hello.txt")
        try Data("modifié".utf8).write(to: edited)
        let second = try await manager.extract(sourceURL: source, destinationDir: tmp)

        XCTAssertEqual(first.lastPathComponent, "disque 2")
        XCTAssertEqual(second.lastPathComponent, "disque 3")
        XCTAssertEqual(try Data(contentsOf: source), before)
        XCTAssertEqual(try String(contentsOf: edited, encoding: .utf8), "modifié")
        XCTAssertEqual(try leftovers(), [])
    }

    /// Tous les formats passent par le dossier temporaire (hdiutil ajoute parfois une extension).
    func testEveryNativeFormatIsDeliveredUnderItsName() async throws {
        let source = try await makeISO("all.iso")
        for target in ConvertTargetFormat.allCases where !target.requiresQemu {
            let output = try await manager.convert(sourceURL: source, targetFormat: target, destinationDir: tmp.appendingPathComponent("conv"), extractAudioTracks: false)
            XCTAssertEqual(output.lastPathComponent, "all.\(target.fileExtension)")
            XCTAssertTrue(fm.fileExists(atPath: output.path), target.rawValue)
        }
        let folder = tmp.appendingPathComponent("files", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = try file("files/a.txt")
        for format in CreateOutputFormat.allCases {
            var opts = CreateImageOptions(destinationURL: tmp.appendingPathComponent("made.\(format.fileExtension)"))
            opts.sourceURLs = [folder]
            opts.outputFormat = format
            opts.computeSHA256 = false
            _ = try await manager.createImage(options: opts)
            for output in MountManager.createOutputs(format: format, destination: opts.destinationURL) {
                XCTAssertTrue(fm.fileExists(atPath: output.path), output.lastPathComponent)
            }
        }
        XCTAssertEqual(try leftovers(), [])
    }

    func testCueWithAudioNeverReusesExistingAudioFolder() async throws {
        _ = try file("cd.bin", String(repeating: "a", count: 2048 + 2352))
        let cue = try file("cd.cue", "FILE \"cd.bin\" BINARY\n  TRACK 01 MODE1/2048\n    INDEX 01 00:00:00\n  TRACK 02 AUDIO\n    INDEX 01 00:00:01\n")
        let first = try await manager.convert(sourceURL: cue, targetFormat: .iso, destinationDir: tmp, extractAudioTracks: true)
        let second = try await manager.convert(sourceURL: cue, targetFormat: .iso, destinationDir: tmp, extractAudioTracks: true)
        XCTAssertEqual(first.lastPathComponent, "cd.iso")
        XCTAssertEqual(second.lastPathComponent, "cd 2.iso")
        XCTAssertTrue(fm.fileExists(atPath: tmp.appendingPathComponent("cd-Audio/cd-Track02.wav").path))
        XCTAssertTrue(fm.fileExists(atPath: tmp.appendingPathComponent("cd 2-Audio/cd-Track02.wav").path))
        XCTAssertEqual(try leftovers(), [])
    }

    func testDecodersRefuseExistingOutput() throws {
        let source = try file("x.bin", String(repeating: "a", count: 4096))
        XCTAssertThrowsError(try OpticalDecoders.decodeCueOrBinToISO(sourceURL: source, outputISOURL: source))
        XCTAssertEqual(try Data(contentsOf: source).count, 4096)
    }
}
