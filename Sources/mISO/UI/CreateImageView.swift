import AppKit
import mISOCore
import SwiftUI
import UniformTypeIdentifiers

/// Écran 2 : Créer une image disque (préréglages à gauche + 2 panneaux équilibrés + CTA ambre).
struct CreateImageView: View {
    @ObservedObject var state: AppState
    @State private var activePreset: String = "iso"
    @State private var isDropTargeted = false

    var body: some View {
        HStack(spacing: 0) {
            // Barre latérale des préréglages (256 px, filigrane 5 %)
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("create.presets").uppercased())
                        .ui(Socle.T.eyebrow)
                        .foregroundStyle(Socle.C.textMuted)

                    VStack(spacing: 3) {
                        presetRow("iso", title: L("create.preset.iso"))
                        presetRow("dmg", title: L("create.preset.dmg"))
                        presetRow("vault", title: L("create.preset.vault"))
                        presetRow("optical", title: L("create.preset.optical"))
                        presetRow("raw", title: L("create.preset.raw"))
                    }
                }

                Spacer()

                // Encart rassurant Socle (fond surfaceRaised, filet gauche accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("create.safeNoteTitle"))
                        .ui(Socle.T.labelStrong)
                        .foregroundStyle(Socle.C.textStrong)
                    Text(L("create.safeNoteBody"))
                        .ui(Socle.T.meta)
                        .foregroundStyle(Socle.C.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Socle.C.surfaceRaised, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))
                .overlay(alignment: .leading) {
                    Rectangle().fill(Socle.C.accentText).frame(width: 3)
                }
            }
            .padding(12)
            .scrollWhenTall()
            .frame(width: Look.width(256))
            .frame(maxHeight: .infinity)
            .socleWatermark { DiscWatermarkMark() }
            .background(Socle.C.surface)
            .overlay(alignment: .trailing) { Rectangle().fill(Socle.C.border).frame(width: 1) }

            // Zone de travail
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("create.title"))
                        .ui(Socle.T.heading)
                        .foregroundStyle(Socle.C.textStrong)
                    Text(L("create.subtitle"))
                        .ui(Socle.T.body)
                        .foregroundStyle(Socle.C.accentText)
                }

                HStack(alignment: .top, spacing: 16) {
                    // Panneau gauche : 1. Source et destination
                    VStack(alignment: .leading, spacing: 12) {
                        Text(L("create.step1"))
                            .ui(Socle.T.title)
                            .foregroundStyle(Socle.C.textStrong)

                        // Sélecteur mode source
                        HStack(spacing: 2) {
                            modeSegment(.files, title: L("create.mode.files"))
                            modeSegment(.blank, title: L("create.mode.blank"))
                            modeSegment(.volume, title: L("create.mode.volume"))
                        }
                        .padding(3)
                        .background(Socle.C.bgSunken, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                        .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))

                        sourceEditor

                        // Destination
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("create.saveAs"))
                                .ui(Socle.T.meta)
                                .fontWeight(.semibold)
                                .foregroundStyle(Socle.C.textMuted)
                            HStack(spacing: 8) {
                                TextField("", text: Binding(
                                    get: { state.createDestURL.path },
                                    set: { state.createDestURL = URL(fileURLWithPath: $0) }
                                ))
                                .ui(Socle.T.mono)
                                .socleField()

                                Button(L("create.choose")) {
                                    chooseDestination()
                                }
                                .buttonStyle(SocleCompactButtonStyle(height: 36))
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Socle.C.surface, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                    .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))

                    // Panneau droit : 2. Format et options
                    VStack(alignment: .leading, spacing: 12) {
                        Text(L("create.step2"))
                            .ui(Socle.T.title)
                            .foregroundStyle(Socle.C.textStrong)

                        // Grille 3x2 formats de sortie
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                            formatCard(.iso, sub: L("create.fmt.iso"))
                            formatCard(.dmg, sub: L("create.fmt.dmg"))
                            formatCard(.img, sub: L("create.fmt.img"))
                            formatCard(.cdr, sub: L("create.fmt.cdr"))
                            formatCard(.cueBin, sub: L("create.fmt.cue"))
                            formatCard(.sparse, sub: L("create.fmt.sparse"))
                        }

                        // Nom du volume
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("create.volumeName"))
                                .ui(Socle.T.meta)
                                .fontWeight(.semibold)
                                .foregroundStyle(Socle.C.textMuted)
                            TextField("", text: $state.createVolumeName)
                                .ui(Socle.T.body)
                                .socleField()
                        }

                        // FS + Compression
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L("create.fileSystem"))
                                    .ui(Socle.T.meta)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(Socle.C.textMuted)
                                Picker("", selection: $state.createFileSystem) {
                                    ForEach(ImageFileSystem.allCases) { fs in
                                        Text(fs.rawValue).tag(fs)
                                    }
                                }
                                .labelsHidden()
                                .frame(maxWidth: .infinity, minHeight: 34)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L("create.compression"))
                                    .ui(Socle.T.meta)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(Socle.C.textMuted)
                                Picker("", selection: $state.createCompression) {
                                    Text(L("create.comp.lzfse")).tag(ImageCompression.lzfse)
                                    Text(L("create.comp.zlib")).tag(ImageCompression.zlib)
                                    Text(L("create.comp.bzip2")).tag(ImageCompression.bzip2)
                                    Text(L("create.comp.none")).tag(ImageCompression.none)
                                    Text(L("create.comp.rw")).tag(ImageCompression.readWrite)
                                }
                                .labelsHidden()
                                .disabled(state.createFormat != .dmg)
                                .frame(maxWidth: .infinity, minHeight: 34)
                            }
                        }

                        // Chiffrement (DMG / Sparse) + mot de passe
                        if state.createFormat == .dmg || state.createFormat == .sparse {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L("create.encryption"))
                                        .ui(Socle.T.meta)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(Socle.C.textMuted)
                                    Picker("", selection: $state.createEncryption) {
                                        Text(L("create.enc.none")).tag(ImageEncryption.none)
                                        Text("AES-128").tag(ImageEncryption.aes128)
                                        Text("AES-256").tag(ImageEncryption.aes256)
                                    }
                                    .labelsHidden()
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                }
                                if state.createEncryption != .none {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(L("create.password"))
                                            .ui(Socle.T.meta)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(Socle.C.textMuted)
                                        SecureField("", text: $state.createPassword)
                                            .socleField()
                                    }
                                }
                            }
                        }

                        // Cases à cocher Socle
                        VStack(alignment: .leading, spacing: 8) {
                            SocleCheckbox(label: L("create.optMount"), isOn: $state.createMountAfter)
                            SocleCheckbox(label: L("create.optSHA"), isOn: $state.createComputeSHA)
                            SocleCheckbox(label: L("create.optLibrary"), isOn: $state.createAddToLibrary)
                        }
                        .padding(.top, 2)

                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Socle.C.surface, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                    .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))
                }

                // Pied de création : résumé / progression + bouton ambre
                HStack(spacing: 12) {
                    if let p = state.progressValue, state.isWorking {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(state.progressLabel)
                                    .ui(Socle.T.meta)
                                    .foregroundStyle(Socle.C.textMuted)
                                Spacer()
                                Text("\(Int((p * 100).rounded())) %")
                                    .ui(Socle.T.labelStrong)
                                    .monospacedDigit()
                                    .foregroundStyle(Socle.C.accentText)
                            }
                            ProgressView(value: p)
                                .progressViewStyle(.linear)
                                .tint(Socle.C.accent)
                        }
                        .frame(maxWidth: 420)
                    } else {
                        Text(summaryText)
                            .ui(Socle.T.meta)
                            .foregroundStyle(Socle.C.textMuted)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    Spacer()

                    Button(L("create.reset")) {
                        state.createSourceURLs.removeAll()
                        state.createPassword = ""
                    }
                    .buttonStyle(SocleCompactButtonStyle(height: 36))
                    .disabled(state.isWorking)

                    Button(L("create.cta")) {
                        state.runCreateImage()
                    }
                    .buttonStyle(LookButtonStyle(.action, height: 38))
                    .frame(width: Look.width(190))
                    .disabled(state.isWorking)
                }
                .padding(.top, 10)
                .overlay(alignment: .top) { Rectangle().fill(Socle.C.border).frame(height: 1) }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .scrollWhenTall()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Socle.C.bg)
        }
    }

    @ViewBuilder
    private var sourceEditor: some View {
        switch state.createSourceMode {
        case .files:
            VStack(spacing: 8) {
                Group {
                    if state.createSourceURLs.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "folder.badge.plus")
                                .font(.ui(size: 22))
                                .foregroundStyle(Socle.C.textMuted)
                            Text(L("create.emptySources"))
                                .ui(Socle.T.meta)
                                .foregroundStyle(Socle.C.textMuted)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            VStack(spacing: 5) {
                                ForEach(state.createSourceURLs, id: \.self) { url in
                                    HStack(spacing: 8) {
                                        Image(systemName: url.hasDirectoryPath ? "folder.fill" : "doc.fill")
                                            .font(.ui(size: 14))
                                            .foregroundStyle(Socle.C.accentText)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(url.lastPathComponent)
                                                .ui(Socle.T.labelStrong)
                                                .foregroundStyle(Socle.C.textStrong)
                                                .socleRowName(url.lastPathComponent)
                                            Text(url.deletingLastPathComponent().path)
                                                .ui(Socle.T.meta)
                                                .foregroundStyle(Socle.C.textMuted)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                        Spacer()
                                        Button(L("create.remove")) {
                                            state.createSourceURLs.removeAll { $0 == url }
                                        }
                                        .buttonStyle(SocleCompactButtonStyle(height: 26, horizontalPadding: 9))
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 7)
                                    .background(Socle.C.surface, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                                    .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))
                                }
                            }
                            .padding(6)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(isDropTargeted ? Socle.C.surfaceHover : Socle.C.bgSunken)
                .overlay(Rectangle().stroke(isDropTargeted ? Socle.C.accent : Socle.C.border, lineWidth: 1))
                .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                    loadDroppedURLs(providers) { urls in
                        for u in urls where !state.createSourceURLs.contains(u) {
                            state.createSourceURLs.append(u)
                        }
                    }
                    return true
                }

                HStack(spacing: 8) {
                    Button(L("create.addFolder")) { pickSources(directories: true) }
                        .buttonStyle(LookButtonStyle(.secondary, height: 34))
                    Button(L("create.addFiles")) { pickSources(directories: false) }
                        .buttonStyle(LookButtonStyle(.secondary, height: 34))
                }
            }

        case .blank:
            VStack(alignment: .leading, spacing: 10) {
                Text(L("create.blankSize"))
                    .ui(Socle.T.meta)
                    .fontWeight(.semibold)
                    .foregroundStyle(Socle.C.textMuted)
                HStack(spacing: 8) {
                    TextField("", value: $state.createBlankSizeMB, format: .number)
                        .ui(Socle.T.bodyLg)
                        .socleValue()
                        .socleField()
                    ForEach([256, 700, 2048, 4700], id: \.self) { mb in
                        Button("\(mb) Mo") { state.createBlankSizeMB = mb }
                            .buttonStyle(SocleCompactButtonStyle(height: 36, horizontalPadding: 10))
                    }
                }
                Spacer()
            }

        case .volume:
            let vols = HdiutilEngine.listCaptureableVolumes()
            VStack(alignment: .leading, spacing: 8) {
                Text(L("create.selectVolume"))
                    .ui(Socle.T.meta)
                    .fontWeight(.semibold)
                    .foregroundStyle(Socle.C.textMuted)
                if vols.isEmpty {
                    Text(L("create.noVolumes"))
                        .ui(Socle.T.body)
                        .foregroundStyle(Socle.C.textMuted)
                } else {
                    ScrollView {
                        VStack(spacing: 5) {
                            ForEach(vols, id: \.path) { vol in
                                let on = state.createSourceVolume == vol.path
                                Button {
                                    state.createSourceVolume = vol.path
                                    state.createVolumeName = vol.lastPathComponent
                                } label: {
                                    HStack {
                                        Image(systemName: "externaldrive.fill")
                                            .font(.ui(size: 15))
                                            .foregroundStyle(on ? Socle.C.onAccentFill : Socle.C.accentText)
                                        Text(vol.lastPathComponent)
                                            .ui(Socle.T.labelStrong)
                                            .foregroundStyle(on ? Socle.C.onAccentFill : Socle.C.textStrong)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: 36)
                                    .background(on ? Socle.C.accentFill : Socle.C.control, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                Spacer()
            }
        }
    }

    private var summaryText: String {
        if state.createSourceMode == .blank {
            return L("create.summaryBlank", state.createBlankSizeMB, state.createFormat.extLabel)
        }
        return L("create.summary", state.createSourceURLs.count, Formatters.byteString(estimatedSourceBytes), state.createFormat.extLabel)
    }

    private var estimatedSourceBytes: Int64 {
        var total: Int64 = 0
        for url in state.createSourceURLs {
            if let sz = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) {
                total += sz
            }
        }
        return total
    }

    @ViewBuilder
    private func presetRow(_ id: String, title: String) -> some View {
        let on = activePreset == id
        Button {
            activePreset = id
            state.applyCreatePreset(id)
        } label: {
            Text(title)
                .ui(on ? Socle.T.labelStrong : Socle.T.label)
                .foregroundStyle(on ? Socle.C.textStrong : Socle.C.text)
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                .padding(.horizontal, 10)
                .background(on ? Socle.C.surfaceSelected : Color.clear, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func modeSegment(_ mode: CreateSourceMode, title: String) -> some View {
        let on = state.createSourceMode == mode
        Button {
            state.createSourceMode = mode
        } label: {
            Text(title)
                .ui(Socle.T.label)
                .fontWeight(on ? .semibold : .medium)
                .foregroundStyle(on ? Socle.C.onAccentFill : Socle.C.textMuted)
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(on ? Socle.C.accentFill : Color.clear, in: RoundedRectangle(cornerRadius: 3))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func formatCard(_ fmt: CreateOutputFormat, sub: String) -> some View {
        let on = state.createFormat == fmt
        Button {
            state.createFormat = fmt
            state.syncCreateDestinationExtension()
        } label: {
            VStack(spacing: 2) {
                Text(fmt.extLabel)
                    .ui(Socle.T.labelStrong)
                    .foregroundStyle(on ? Socle.C.onAccentFill : Socle.C.textStrong)
                Text(sub)
                    .ui(Socle.T.caption)
                    .foregroundStyle(on ? Socle.C.onAccentFill.opacity(0.85) : Socle.C.textMuted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(on ? Socle.C.accentFill : Socle.C.control, in: RoundedRectangle(cornerRadius: Socle.M.radius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pickSources(directories: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = directories
        panel.canChooseFiles = !directories
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            for u in panel.urls where !state.createSourceURLs.contains(u) {
                state.createSourceURLs.append(u)
            }
            if let first = panel.urls.first {
                let base = first.deletingPathExtension().lastPathComponent
                state.createVolumeName = base.uppercased().replacingOccurrences(of: " ", with: "_").prefix(28).description
                state.suggestCreateDestination(first.deletingLastPathComponent().appendingPathComponent("\(base).\(state.createFormat.fileExtension)"))
            }
        }
    }

    private func chooseDestination() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = state.createDestURL.lastPathComponent
        panel.directoryURL = state.createDestURL.deletingLastPathComponent()
        if panel.runModal() == .OK, let url = panel.url {
            state.createDestURL = url
            // Le panneau vient de demander « Remplacer ? » si ce fichier existe.
            state.confirmedReplacePath = FileSafety.exists(url) ? url.path : nil
        }
    }
}

/// Case à cocher plate Socle (boîte 16 x 16, coche nette).
struct SocleCheckbox: View {
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(isOn ? Socle.C.accent : Color.clear)
                        .frame(width: 17, height: 17)
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(isOn ? Socle.C.accent : Socle.C.borderControl, lineWidth: 1.2)
                        )
                    if isOn {
                        Image(systemName: "checkmark")
                            .font(.ui(size: 10, weight: .bold))
                            .foregroundStyle(Socle.C.onAccent)
                    }
                }
                Text(label)
                    .ui(Socle.T.body)
                    .foregroundStyle(Socle.C.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
