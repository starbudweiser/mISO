import AppKit
import Combine
import Foundation
import mISOCore
import SwiftUI

enum MainTab: String, CaseIterable, Identifiable {
    case library
    case create
    case convert
    var id: String { rawValue }
}

enum SidebarFilter: String, CaseIterable, Identifiable {
    case all
    case mounted
    case pinned
    case recent
    var id: String { rawValue }
}

/// État central réactif de mISO.
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    let store: LibraryStore
    let mountManager: MountManager

    // Navigation
    @Published var activeTab: MainTab = .library
    @Published var sidebarFilter: SidebarFilter = .all
    @Published var activeFamily: FormatFamily? = nil
    @Published var searchQuery: String = ""

    // Bibliothèque
    @Published var items: [DiskImageItem] = []
    @Published var selectedItemID: UUID? = nil
    @Published var mountedVolumes: [MountedVolumeInfo] = []

    // Opérations & notifications
    @Published var isWorking: Bool = false
    @Published var statusMessage: String? = nil
    @Published var errorMessage: String? = nil
    @Published var progressValue: Double? = nil
    @Published var progressLabel: String = ""

    // Écran Créer
    @Published var createSourceMode: CreateSourceMode = .files
    @Published var createSourceURLs: [URL] = []
    @Published var createSourceVolume: String = ""
    @Published var createBlankSizeMB: Int = 512
    @Published var createDestURL: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Desktop/Nouvelle-Image.iso") {
        didSet { confirmedReplacePath = nil }
    }
    /// Destination dont le panneau d'enregistrement a déjà confirmé le remplacement.
    var confirmedReplacePath: String?
    @Published var createFormat: CreateOutputFormat = .iso
    @Published var createVolumeName: String = "MISO_DISC"
    @Published var createFileSystem: ImageFileSystem = .isoUdf
    @Published var createCompression: ImageCompression = .lzfse
    @Published var createEncryption: ImageEncryption = .none
    @Published var createPassword: String = ""
    @Published var createMountAfter: Bool = true
    @Published var createComputeSHA: Bool = true
    @Published var createAddToLibrary: Bool = true

    // Écran Convertir & Extraire
    @Published var batchQueue: [QueueItem] = []
    @Published var batchOperation: BatchOperation = .convert
    @Published var convertTargetFormat: ConvertTargetFormat = .iso
    @Published var convertDestDir: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
    @Published var convertAddToLibrary: Bool = true
    @Published var convertMountAfter: Bool = false
    @Published var convertExtractAudio: Bool = true
    private var batchTask: Task<Void, Never>?

    // Réglages (persistés dans UserDefaults)
    @Published var presenceMode: PresenceMode {
        didSet {
            UserDefaults.standard.set(presenceMode.rawValue, forKey: "miso.presence")
            PresenceController.shared.apply(mode: presenceMode)
        }
    }
    @Published var themeChoice: AppThemeChoice {
        didSet {
            UserDefaults.standard.set(themeChoice.rawValue, forKey: "miso.theme")
            applyTheme()
        }
    }
    @Published var languageOverride: String {
        didSet {
            UserDefaults.standard.set(languageOverride, forKey: "miso.lang")
            L10n.overrideLang = languageOverride
            objectWillChange.send()
            PresenceController.shared.rebuildStatusMenu()
        }
    }
    @Published var openInFinderAfterMount: Bool {
        didSet { UserDefaults.standard.set(openInFinderAfterMount, forKey: "miso.openFinder") }
    }
    @Published var autoInstallUpdates: Bool {
        didSet { UserDefaults.standard.set(autoInstallUpdates, forKey: "miso.autoInstallUpdates") }
    }

    @Published var engines: [ExternalEngineInfo] = []
    @Published var cacheSizeBytes: Int64 = 0
    @Published var finderExtensionActive: Bool = false

    private var workspaceObservers: [NSObjectProtocol] = []

    init() {
        let store = LibraryStore()
        self.store = store
        self.mountManager = MountManager(cacheDir: store.cacheDir)

        let ud = UserDefaults.standard
        let pRaw = ud.string(forKey: "miso.presence") ?? PresenceMode.both.rawValue
        self.presenceMode = PresenceMode(rawValue: pRaw) ?? .both
        let tRaw = ud.string(forKey: "miso.theme") ?? AppThemeChoice.dark.rawValue
        self.themeChoice = AppThemeChoice(rawValue: tRaw) ?? .dark
        let lang = ud.string(forKey: "miso.lang") ?? "system"
        self.languageOverride = lang
        L10n.overrideLang = lang
        self.openInFinderAfterMount = ud.object(forKey: "miso.openFinder") as? Bool ?? true
        self.autoInstallUpdates = ud.object(forKey: "miso.autoInstallUpdates") as? Bool ?? false

        self.items = store.load()
        if let first = items.first { self.selectedItemID = first.id }
        self.engines = ExternalTools.detectEngines()
        self.cacheSizeBytes = store.cacheSizeBytes()

        setupWorkspaceObservers()
    }

    func bootstrap() {
        applyTheme()
        Task {
            await refreshMountedState()
            await refreshFinderExtensionStatus()
        }
    }

    func applyTheme() {
        switch themeChoice {
        case .dark: Socle.apply(.dark)
        case .light: Socle.apply(.light)
        case .system: Socle.apply(.system)
        }
    }

    private func setupWorkspaceObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            let obs = nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in await self?.refreshMountedState() }
            }
            workspaceObservers.append(obs)
        }
    }

    // MARK: - Vues filtrées

    var mountedItems: [DiskImageItem] {
        items.filter(\.isMounted)
    }

    var totalMountedBytes: Int64 {
        mountedItems.reduce(0) { $0 + $1.sizeBytes }
    }

    var mountedSummaryText: String {
        let count = mountedItems.count
        if count == 0 { return L("bar.noneMounted") }
        let size = Formatters.byteString(totalMountedBytes)
        if count == 1 { return L("bar.mountedSingle", size) }
        return L("bar.mountedSummary", count, size)
    }

    var filteredItems: [DiskImageItem] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return items.filter { item in
            switch sidebarFilter {
            case .all: break
            case .mounted: if !item.isMounted { return false }
            case .pinned: if !item.isPinned { return false }
            case .recent:
                let cutoff = Date().addingTimeInterval(-30 * 86400)
                if (item.lastMountedAt ?? item.addedAt) < cutoff { return false }
            }
            if let fam = activeFamily, item.format.family != fam { return false }
            if !q.isEmpty {
                let hay = "\(item.fileName) .\(item.format.ext) \(item.fileSystem) \(item.mountPoint ?? "") \(item.note)".lowercased()
                if !hay.contains(q) { return false }
            }
            return true
        }
    }

    var selectedItem: DiskImageItem? {
        guard let id = selectedItemID else { return filteredItems.first }
        return items.first(where: { $0.id == id }) ?? filteredItems.first
    }

    // MARK: - Synchronisation des montages macOS réels

    func refreshMountedState() async {
        let mounted = await mountManager.refreshMounted()
        self.mountedVolumes = mounted

        // Associe les volumes montés aux éléments de la bibliothèque (et ajoute les montages externes détectés)
        var byPath: [String: MountedVolumeInfo] = [:]
        for v in mounted {
            byPath[v.imagePath] = v
        }

        for idx in items.indices {
            let p = items[idx].path
            let backing = await mountManager.backingPath(for: p)
            if let match = byPath[p] ?? (backing.flatMap { byPath[$0] }) {
                items[idx].isMounted = true
                items[idx].mountPoint = match.mountPoint
                items[idx].deviceNode = match.deviceNode
                items[idx].isReadOnly = match.readOnly
                if items[idx].partitions.isEmpty && !match.partitions.isEmpty {
                    items[idx].partitions = match.partitions
                }
            } else {
                items[idx].isMounted = false
                items[idx].mountPoint = nil
                items[idx].deviceNode = nil
            }
        }

        // Ajoute automatiquement toute image montée depuis le Finder qui n'est pas encore suivie
        let knownPaths = Set(items.map(\.path))
        let knownBackings = await mountManager.currentBackingPaths()
        for v in mounted {
            if !knownPaths.contains(v.imagePath) && !knownBackings.contains(v.imagePath) {
                if let inspected = try? await mountManager.inspect(url: URL(fileURLWithPath: v.imagePath)) {
                    var item = inspected
                    item.isMounted = true
                    item.mountPoint = v.mountPoint
                    item.deviceNode = v.deviceNode
                    item.isReadOnly = v.readOnly
                    item.lastMountedAt = Date()
                    if item.partitions.isEmpty { item.partitions = v.partitions }
                    items.insert(item, at: 0)
                }
            }
        }

        if selectedItemID == nil, let first = items.first {
            selectedItemID = first.id
        }
        cacheSizeBytes = store.cacheSizeBytes()
        PresenceController.shared.rebuildStatusMenu()
    }

    // MARK: - Actions Montage / Éjection

    func mount(url: URL, silent: Bool = false) {
        Task {
            await mountAsync(url: url, readOnly: true, password: nil, silent: silent)
        }
    }

    func mountItem(_ item: DiskImageItem) {
        Task {
            await mountAsync(url: item.url, readOnly: true, password: nil, silent: false)
        }
    }

    func mountAsync(url: URL, readOnly: Bool, password: String?, silent: Bool) async {
        let std = url.standardizedFileURL
        errorMessage = nil
        isWorking = true
        statusMessage = L("insp.working")
        defer {
            isWorking = false
            progressValue = nil
            statusMessage = nil
        }

        do {
            // Ajoute ou met à jour l'élément dans la bibliothèque
            var item: DiskImageItem
            if let existing = items.first(where: { $0.path == std.path }) {
                item = existing
            } else {
                item = try await mountManager.inspect(url: std)
                items.insert(item, at: 0)
            }
            selectedItemID = item.id

            let result = try await mountManager.mount(url: std, readOnly: readOnly, password: password) { p in
                Task { @MainActor in self.progressValue = p }
            }

            if let idx = items.firstIndex(where: { $0.id == item.id }) {
                items[idx].isMounted = true
                items[idx].mountPoint = result.volume.mountPoint
                items[idx].deviceNode = result.volume.deviceNode
                items[idx].isReadOnly = result.volume.readOnly
                items[idx].lastMountedAt = Date()
                if items[idx].partitions.isEmpty {
                    items[idx].partitions = result.volume.partitions
                }
                if result.backingPath != std.path {
                    items[idx].cachedBackingPath = result.backingPath
                }
            }
            store.save(items)
            cacheSizeBytes = store.cacheSizeBytes()
            PresenceController.shared.rebuildStatusMenu()

            if openInFinderAfterMount && !silent && result.volume.mountPoint.hasPrefix("/") {
                NSWorkspace.shared.open(URL(fileURLWithPath: result.volume.mountPoint))
            }
        } catch MISOError.passwordRequired {
            if let pwd = promptForPassword(fileName: std.lastPathComponent) {
                await mountAsync(url: std, readOnly: readOnly, password: pwd, silent: silent)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func eject(_ item: DiskImageItem) {
        guard let target = item.deviceNode ?? item.mountPoint else { return }
        Task {
            errorMessage = nil
            do {
                try await mountManager.unmount(deviceOrMountPoint: target, originalPath: item.path)
                await refreshMountedState()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func ejectAll() {
        let targets = mountedItems
        guard !targets.isEmpty else { return }
        Task {
            errorMessage = nil
            for item in targets {
                if let target = item.deviceNode ?? item.mountPoint {
                    try? await mountManager.unmount(deviceOrMountPoint: target, originalPath: item.path)
                }
            }
            await refreshMountedState()
        }
    }

    func togglePin(_ item: DiskImageItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].isPinned.toggle()
        store.save(items)
    }

    func removeFromLibrary(_ item: DiskImageItem) {
        items.removeAll { $0.id == item.id }
        if selectedItemID == item.id { selectedItemID = items.first?.id }
        store.save(items)
    }

    func computeSHA(for item: DiskImageItem) {
        Task {
            isWorking = true
            progressValue = 0
            defer { isWorking = false; progressValue = nil }
            do {
                let hash = try await HashVerifier.sha256(of: item.url) { p in
                    Task { @MainActor in self.progressValue = p }
                }
                if let idx = items.firstIndex(where: { $0.id == item.id }) {
                    items[idx].sha256 = hash
                    store.save(items)
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func revealInFinder(_ item: DiskImageItem) {
        if let mp = item.mountPoint, item.isMounted {
            NSWorkspace.shared.open(URL(fileURLWithPath: mp))
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([item.url])
        }
    }

    // MARK: - Ouverture / Dépôt de fichiers ou dossiers

    func handleDroppedOrOpenedURLs(_ urls: [URL], autoMount: Bool = true) {
        var imageURLs: [URL] = []
        var sourceItems: [URL] = []
        for url in urls {
            var isDir: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            guard exists else { continue }
            if !isDir.boolValue && DiskImageFormat.detect(url: url) != nil {
                imageURLs.append(url)
            } else if url.pathExtension.lowercased() == "sparsebundle" {
                imageURLs.append(url)
            } else {
                sourceItems.append(url)
            }
        }

        if !imageURLs.isEmpty {
            activeTab = .library
            for img in imageURLs {
                if autoMount {
                    mount(url: img)
                } else {
                    Task {
                        if let inspected = try? await mountManager.inspect(url: img) {
                            if !items.contains(where: { $0.path == inspected.path }) {
                                items.insert(inspected, at: 0)
                                store.save(items)
                            }
                            selectedItemID = inspected.id
                        }
                    }
                }
            }
        } else if !sourceItems.isEmpty {
            prepareCreateFromURLs(sourceItems)
        }
    }

    func prepareCreateFromURLs(_ urls: [URL]) {
        createSourceMode = .files
        createSourceURLs = urls
        if let first = urls.first {
            let base = first.deletingPathExtension().lastPathComponent
            createVolumeName = base.uppercased().replacingOccurrences(of: " ", with: "_").prefix(28).description
            let dir = first.deletingLastPathComponent()
            suggestCreateDestination(dir.appendingPathComponent("\(base).\(createFormat.fileExtension)"))
        }
        activeTab = .create
    }

    func sendToConvert(_ item: DiskImageItem, operation: BatchOperation = .convert) {
        let q = QueueItem(url: item.url, format: item.format, sizeBytes: item.sizeBytes)
        if !batchQueue.contains(where: { $0.url == q.url }) {
            batchQueue.append(q)
        }
        batchOperation = operation
        convertDestDir = item.url.deletingLastPathComponent()
        activeTab = .convert
    }

    // MARK: - Création d'image

    func applyCreatePreset(_ preset: String) {
        switch preset {
        case "iso":
            createFormat = .iso
            createFileSystem = .isoUdf
            createEncryption = .none
        case "dmg":
            createFormat = .dmg
            createFileSystem = .apfs
            createCompression = .lzfse
            createEncryption = .none
        case "vault":
            createFormat = .dmg
            createFileSystem = .apfs
            createCompression = .readWrite
            createEncryption = .aes256
        case "optical":
            createFormat = .cueBin
            createFileSystem = .isoUdf
            createEncryption = .none
        case "raw":
            createFormat = .img
            createFileSystem = .exFAT
            createEncryption = .none
        default: break
        }
        syncCreateDestinationExtension()
    }

    func syncCreateDestinationExtension() {
        let base = createDestURL.deletingPathExtension()
        createDestURL = base.appendingPathExtension(createFormat.fileExtension)
    }

    /// Nom proposé d'office : toujours libre.
    func suggestCreateDestination(_ url: URL) {
        let format = createFormat
        createDestURL = FileSafety.freeURL(url) { MountManager.createOutputs(format: format, destination: $0) }
    }

    /// Retourne `nil` si l'utilisateur renonce, sinon s'il faut remplacer l'existant.
    private func resolveCreateDestination() -> Bool? {
        let format = createFormat
        let outputs = MountManager.createOutputs(format: format, destination: createDestURL)
        let existing = outputs.filter(FileSafety.exists)
        guard !existing.isEmpty else { return false }

        // Une source ne se remplace jamais : le moteur refuse avec un message clair.
        var opts = CreateImageOptions(destinationURL: createDestURL)
        opts.sourceMode = createSourceMode
        opts.sourceURLs = createSourceURLs
        opts.sourceVolumePath = createSourceVolume
        let sources = MountManager.createSources(opts)
        if outputs.contains(where: { FileSafety.conflicts($0, with: sources) }) { return false }

        // Le panneau a confirmé le fichier choisi, pas le .BIN qui l'accompagne.
        if existing.allSatisfy({ $0.path == confirmedReplacePath }) { return true }

        let alert = NSAlert()
        alert.messageText = L("replace.title", existing.map(\.lastPathComponent).joined(separator: ", "))
        alert.informativeText = L("replace.body")
        alert.addButton(withTitle: L("replace.keepBoth"))
        alert.addButton(withTitle: L("replace.confirm")).hasDestructiveAction = true
        alert.addButton(withTitle: L("pwd.cancel")).keyEquivalent = "\u{1b}"
        switch alert.runCenteredOnAppWindow() {
        case .alertFirstButtonReturn:
            suggestCreateDestination(createDestURL)
            return false
        case .alertSecondButtonReturn:
            return true
        default:
            return nil
        }
    }

    func runCreateImage() {
        guard !isWorking, let replaceExisting = resolveCreateDestination() else { return }
        isWorking = true
        Task {
            errorMessage = nil
            isWorking = true
            progressValue = 0.05
            progressLabel = createDestURL.lastPathComponent
            defer {
                isWorking = false
                progressValue = nil
                progressLabel = ""
            }

            var opts = CreateImageOptions(destinationURL: createDestURL)
            opts.replaceExisting = replaceExisting
            confirmedReplacePath = nil
            opts.sourceMode = createSourceMode
            opts.sourceURLs = createSourceURLs
            opts.sourceVolumePath = createSourceVolume
            opts.blankSizeMB = createBlankSizeMB
            opts.outputFormat = createFormat
            opts.volumeName = createVolumeName
            opts.fileSystem = createFileSystem
            opts.compression = createCompression
            opts.encryption = (createFormat == .dmg || createFormat == .sparse) ? createEncryption : .none
            opts.password = createPassword
            opts.mountAfterCreate = createMountAfter
            opts.computeSHA256 = createComputeSHA
            opts.addToLibrary = createAddToLibrary

            do {
                let created = try await mountManager.createImage(options: opts) { p in
                    Task { @MainActor in self.progressValue = p }
                }
                if createAddToLibrary {
                    items.removeAll { $0.path == created.path }
                    items.insert(created, at: 0)
                    selectedItemID = created.id
                    store.save(items)
                }
                statusMessage = L("create.done", created.fileName)
                if createMountAfter {
                    await mountAsync(url: created.url, readOnly: opts.encryption == .none, password: opts.password.isEmpty ? nil : opts.password, silent: false)
                }
                activeTab = .library
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Conversion / Extraction en lot

    func addURLsToQueue(_ urls: [URL]) {
        for url in urls {
            guard let fmt = DiskImageFormat.detect(url: url) else { continue }
            if batchQueue.contains(where: { $0.url == url }) { continue }
            let sz = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
            batchQueue.append(QueueItem(url: url, format: fmt, sizeBytes: sz))
        }
    }

    func runBatchQueue() {
        guard !batchQueue.isEmpty else { return }
        batchTask?.cancel()
        batchTask = Task {
            errorMessage = nil
            isWorking = true
            defer {
                isWorking = false
                progressValue = nil
                progressLabel = ""
            }

            for idx in batchQueue.indices {
                if Task.isCancelled { break }
                let entry = batchQueue[idx]
                batchQueue[idx].status = .running(0)
                progressLabel = entry.url.lastPathComponent
                progressValue = 0

                do {
                    switch batchOperation {
                    case .convert:
                        let outURL = try await mountManager.convert(
                            sourceURL: entry.url,
                            targetFormat: convertTargetFormat,
                            destinationDir: convertDestDir,
                            extractAudioTracks: convertExtractAudio
                        ) { p in
                            Task { @MainActor in
                                self.progressValue = p
                                if idx < self.batchQueue.count {
                                    self.batchQueue[idx].status = .running(p)
                                }
                            }
                        }
                        batchQueue[idx].status = .done(outURL.lastPathComponent)
                        if convertAddToLibrary, let inspected = try? await mountManager.inspect(url: outURL) {
                            items.removeAll { $0.path == inspected.path }
                            items.insert(inspected, at: 0)
                            store.save(items)
                        }
                        if convertMountAfter {
                            await mountAsync(url: outURL, readOnly: true, password: nil, silent: false)
                        }

                    case .extract:
                        let outDir = try await mountManager.extract(sourceURL: entry.url, destinationDir: convertDestDir)
                        batchQueue[idx].status = .done(outDir.lastPathComponent)
                        NSWorkspace.shared.open(outDir)

                    case .verify:
                        let hash = try await HashVerifier.sha256(of: entry.url) { p in
                            Task { @MainActor in
                                self.progressValue = p
                                if idx < self.batchQueue.count {
                                    self.batchQueue[idx].status = .running(p)
                                }
                            }
                        }
                        batchQueue[idx].status = .done(Formatters.shortSHA(hash))
                        if let i = items.firstIndex(where: { $0.path == entry.url.standardizedFileURL.path }) {
                            items[i].sha256 = hash
                            store.save(items)
                        }
                    }
                } catch {
                    batchQueue[idx].status = .failed(error.localizedDescription)
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    func cancelBatch() {
        batchTask?.cancel()
        batchTask = nil
    }

    // MARK: - Cache & Moteurs & FinderSync

    func clearCache() {
        Task {
            let active = await mountManager.currentBackingPaths()
            store.clearCache(keeping: active)
            cacheSizeBytes = store.cacheSizeBytes()
        }
    }

    func refreshEngines() {
        engines = ExternalTools.detectEngines()
        Task { await refreshFinderExtensionStatus() }
    }

    func refreshFinderExtensionStatus() async {
        let res = try? await ShellRunner.run("/usr/bin/pluginkit", arguments: ["-m", "-v", "-i", finderExtensionID])
        let out = res?.stdoutString ?? ""
        finderExtensionActive = out.contains("+") && out.contains(finderExtensionID)
    }

    var finderExtensionID: String {
        (Bundle.main.bundleIdentifier ?? "fr.stephan.miso") + ".FinderSync"
    }

    func openFinderExtensionsSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Dialogues natifs centrés

    func openMountFilePanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = L("lib.mountBtn")
        if panel.runModal() == .OK {
            handleDroppedOrOpenedURLs(panel.urls, autoMount: true)
        }
    }

    private func promptForPassword(fileName: String) -> String? {
        let alert = NSAlert()
        alert.messageText = L("pwd.title")
        alert.informativeText = L("pwd.prompt", fileName)
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 26))
        alert.accessoryView = field
        alert.addButton(withTitle: L("pwd.ok"))
        alert.addButton(withTitle: L("pwd.cancel"))
        let response = alert.runCenteredOnAppWindow()
        return response == .alertFirstButtonReturn ? field.stringValue : nil
    }
}
