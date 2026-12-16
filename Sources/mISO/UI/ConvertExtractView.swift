import AppKit
import mISOCore
import SwiftUI
import UniformTypeIdentifiers

/// Écran 3 : Convertir, extraire le contenu sans montage ou vérifier SHA-256 en lot.
struct ConvertExtractView: View {
    @ObservedObject var state: AppState
    @State private var activeShortcut: String = "cue"
    @State private var isDropTargeted = false

    var body: some View {
        HStack(spacing: 0) {
            // Colonne gauche : raccourcis de conversion + filigrane
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("conv.shortcuts").uppercased())
                        .ui(Socle.T.eyebrow)
                        .foregroundStyle(Socle.C.textMuted)

                    VStack(spacing: 3) {
                        shortcutRow("cue", title: L("conv.sc.cue"), op: .convert, target: .iso)
                        shortcutRow("optical", title: L("conv.sc.optical"), op: .convert, target: .iso)
                        shortcutRow("dmg", title: L("conv.sc.dmg"), op: .convert, target: .dmg)
                        shortcutRow("vm", title: L("conv.sc.vm"), op: .convert, target: .img)
                        shortcutRow("extract", title: L("conv.sc.extract"), op: .extract, target: .iso)
                    }
                }

                Spacer()

                VStack(alignment: .leading, spacing: 4) {
                    Text(L("conv.safeNoteTitle"))
                        .ui(Socle.T.labelStrong)
                        .foregroundStyle(Socle.C.textStrong)
                    Text(L("conv.safeNoteBody"))
                        .ui(Socle.T.meta)
                        .foregroundStyle(Socle.C.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Socle.C.surfaceRaised, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))
                .overlay(alignment: .leading) { Rectangle().fill(Socle.C.accentText).frame(width: 3) }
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
                    Text(L("conv.title"))
                        .ui(Socle.T.heading)
                        .foregroundStyle(Socle.C.textStrong)
                    Text(L("conv.subtitle"))
                        .ui(Socle.T.body)
                        .foregroundStyle(Socle.C.accentText)
                }

                HStack(alignment: .top, spacing: 16) {
                    // Panneau gauche : File d'images
                    VStack(alignment: .leading, spacing: 12) {
                        Text(L("conv.step1", state.batchQueue.count))
                            .ui(Socle.T.title)
                            .foregroundStyle(Socle.C.textStrong)

                        Group {
                            if state.batchQueue.isEmpty {
                                VStack(spacing: 6) {
                                    Image(systemName: "arrow.triangle.2.circlepath.circle")
                                        .font(.ui(size: 24))
                                        .foregroundStyle(Socle.C.textMuted)
                                    Text(L("conv.emptyQueue"))
                                        .ui(Socle.T.meta)
                                        .foregroundStyle(Socle.C.textMuted)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 16)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                ScrollView {
                                    VStack(spacing: 5) {
                                        ForEach(state.batchQueue) { item in
                                            HStack(spacing: 10) {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(item.url.lastPathComponent)
                                                        .ui(Socle.T.labelStrong)
                                                        .foregroundStyle(Socle.C.textStrong)
                                                        .socleRowName(item.url.lastPathComponent)
                                                    Text(".\(item.format.ext.uppercased()) · \(Formatters.byteString(item.sizeBytes))")
                                                        .ui(Socle.T.meta)
                                                        .foregroundStyle(Socle.C.textMuted)
                                                }
                                                Spacer()
                                                queueStatusLabel(item.status)
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 8)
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
                            loadDroppedURLs(providers) { urls in state.addURLsToQueue(urls) }
                            return true
                        }

                        HStack(spacing: 8) {
                            Button(L("conv.addImages")) { addImagesPanel() }
                                .buttonStyle(LookButtonStyle(.secondary, height: 34))
                            Button(L("conv.clearQueue")) { state.batchQueue.removeAll() }
                                .buttonStyle(SocleCompactButtonStyle(height: 34))
                                .disabled(state.batchQueue.isEmpty || state.isWorking)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Socle.C.surface, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                    .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))

                    // Panneau droit : Opération et cible
                    VStack(alignment: .leading, spacing: 12) {
                        Text(L("conv.step2"))
                            .ui(Socle.T.title)
                            .foregroundStyle(Socle.C.textStrong)

                        // Opération segmentée
                        HStack(spacing: 2) {
                            opButton(.convert, title: L("conv.op.convert"))
                            opButton(.extract, title: L("conv.op.extract"))
                            opButton(.verify, title: L("conv.op.verify"))
                        }
                        .padding(3)
                        .background(Socle.C.bgSunken, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                        .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))

                        if state.batchOperation == .convert {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                                targetCard(.iso, sub: L("conv.fmt.iso"))
                                targetCard(.dmg, sub: L("conv.fmt.dmg"))
                                targetCard(.img, sub: L("conv.fmt.img"))
                                targetCard(.cdr, sub: L("conv.fmt.cdr"))
                                targetCard(.vhd, sub: L("conv.fmt.vhd"))
                                targetCard(.qcow2, sub: L("conv.fmt.qcow2"))
                            }
                        }

                        if state.batchOperation != .verify {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L("conv.destFolder"))
                                    .ui(Socle.T.meta)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(Socle.C.textMuted)
                                HStack(spacing: 8) {
                                    TextField("", text: Binding(
                                        get: { state.convertDestDir.path },
                                        set: { state.convertDestDir = URL(fileURLWithPath: $0) }
                                    ))
                                    .ui(Socle.T.mono)
                                    .socleField()

                                    Button(L("create.choose")) { pickDestDir() }
                                        .buttonStyle(SocleCompactButtonStyle(height: 36))
                                }
                            }
                        }

                        if state.batchOperation == .convert {
                            VStack(alignment: .leading, spacing: 8) {
                                SocleCheckbox(label: L("conv.optLibrary"), isOn: $state.convertAddToLibrary)
                                SocleCheckbox(label: L("conv.optMount"), isOn: $state.convertMountAfter)
                                SocleCheckbox(label: L("conv.optAudio"), isOn: $state.convertExtractAudio)
                            }
                            .padding(.top, 2)
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Socle.C.surface, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                    .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))
                }

                // Pied : progression + Annuler + bouton ambre
                HStack(spacing: 14) {
                    if let p = state.progressValue, state.isWorking {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(state.progressLabel)
                                    .ui(Socle.T.meta)
                                    .foregroundStyle(Socle.C.textMuted)
                                    .lineLimit(1)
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
                    }

                    Spacer()

                    if state.isWorking {
                        Button(L("conv.cancel")) { state.cancelBatch() }
                            .buttonStyle(SocleCompactButtonStyle(height: 36))
                    }

                    Button(ctaTitle) {
                        state.runBatchQueue()
                    }
                    .buttonStyle(LookButtonStyle(.action, height: 38))
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: 220)
                    .disabled(state.batchQueue.isEmpty || state.isWorking)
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

    private var ctaTitle: String {
        switch state.batchOperation {
        case .convert: return L("conv.ctaConvert")
        case .extract: return L("conv.ctaExtract")
        case .verify: return L("conv.ctaVerify")
        }
    }

    @ViewBuilder
    private func queueStatusLabel(_ status: QueueItem.Status) -> some View {
        switch status {
        case .pending:
            Text(L("conv.statusPending"))
                .ui(Socle.T.meta)
                .foregroundStyle(Socle.C.textMuted)
        case .running(let p):
            Text(L("conv.statusRunning", Int((p * 100).rounded())))
                .ui(Socle.T.meta)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(Socle.C.accentText)
        case .done(let detail):
            Text("\(L("conv.statusDone")) · \(detail)")
                .ui(Socle.T.meta)
                .fontWeight(.semibold)
                .foregroundStyle(Socle.C.successSoft)
                .lineLimit(1)
        case .failed(let err):
            Text(L("conv.statusFailed"))
                .ui(Socle.T.meta)
                .fontWeight(.semibold)
                .foregroundStyle(Socle.C.danger)
                .help(err)
        }
    }

    @ViewBuilder
    private func shortcutRow(_ id: String, title: String, op: BatchOperation, target: ConvertTargetFormat) -> some View {
        let on = activeShortcut == id
        Button {
            activeShortcut = id
            state.batchOperation = op
            state.convertTargetFormat = target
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
    private func opButton(_ op: BatchOperation, title: String) -> some View {
        let on = state.batchOperation == op
        Button {
            state.batchOperation = op
        } label: {
            Text(title)
                .ui(Socle.T.label)
                .fontWeight(on ? .semibold : .medium)
                .foregroundStyle(on ? Socle.C.onAccentFill : Socle.C.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(on ? Socle.C.accentFill : Color.clear, in: RoundedRectangle(cornerRadius: 3))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func targetCard(_ fmt: ConvertTargetFormat, sub: String) -> some View {
        let on = state.convertTargetFormat == fmt
        Button {
            state.convertTargetFormat = fmt
        } label: {
            VStack(spacing: 2) {
                Text(fmt.extLabel)
                    .ui(Socle.T.labelStrong)
                    .foregroundStyle(on ? Socle.C.onAccentFill : Socle.C.textStrong)
                Text(sub)
                    .ui(Socle.T.caption)
                    .foregroundStyle(on ? Socle.C.onAccentFill.opacity(0.85) : Socle.C.textMuted)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(on ? Socle.C.accentFill : Socle.C.control, in: RoundedRectangle(cornerRadius: Socle.M.radius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func addImagesPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            state.addURLsToQueue(panel.urls)
        }
    }

    private func pickDestDir() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            state.convertDestDir = url
        }
    }
}
