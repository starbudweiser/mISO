import AppKit
import mISOCore
import SwiftUI

/// Panneau droit Inspecteur (296 px) : en-tête, fiche clé/valeur, partitions/pistes et actions symétriques.
struct InspectorView: View {
    @ObservedObject var state: AppState
    @State private var copiedNotice = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let item = state.selectedItem {
                // En-tête
                HStack(spacing: 10) {
                    Text(item.format.badgeText)
                        .socle(Socle.T.monoSm)
                        .fontWeight(.bold)
                        .foregroundStyle(Socle.C.accentText)
                        .frame(width: 42, height: 42)
                        .background(Socle.C.control, in: RoundedRectangle(cornerRadius: Socle.M.radius))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.fileName)
                            .socle(Socle.T.title)
                            .foregroundStyle(Socle.C.textStrong)
                            .socleRowName(item.fileName)
                        Text(item.abbreviatedPath)
                            .socle(Socle.T.monoSm)
                            .foregroundStyle(Socle.C.textMuted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(item.path)
                    }
                }

                // Fiche clé / valeur
                VStack(spacing: 7) {
                    kvRow(L("insp.state"), value: item.isMounted ? L("insp.stateMounted") : L("insp.stateIdle"), valueColor: item.isMounted ? Socle.C.successSoft : Socle.C.textStrong)
                    kvRow(L("insp.format"), value: ".\(item.format.ext.uppercased()) · \(item.fileSystem)")
                    kvRow(L("insp.size"), value: item.sizeText, valueColor: Socle.C.accentText)
                    kvRow(L("insp.access"), value: item.isMounted ? (item.isReadOnly ? L("insp.readOnly") : L("insp.readWrite")) : L("insp.stateIdle"))
                    kvRow(L("insp.volume"), value: item.mountPoint ?? "—", mono: true)

                    HStack(spacing: 8) {
                        Text(L("insp.sha"))
                            .socle(Socle.T.meta)
                            .foregroundStyle(Socle.C.textMuted)
                        Spacer()
                        if let sha = item.sha256 {
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(sha, forType: .string)
                                copiedNotice = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copiedNotice = false }
                            } label: {
                                Text(copiedNotice ? L("insp.copySHA") : Formatters.shortSHA(sha))
                                    .socle(Socle.T.monoSm)
                                    .foregroundStyle(copiedNotice ? Socle.C.successSoft : Socle.C.accentText)
                            }
                            .buttonStyle(.plain)
                            .help(sha)
                        } else {
                            Text(L("insp.shaNotComputed"))
                                .socle(Socle.T.meta)
                                .foregroundStyle(Socle.C.textSubtle)
                        }
                    }
                }
                .padding(11)
                .background(Socle.C.bg, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))

                // Partitions et pistes
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("insp.partitions", item.partitions.count).uppercased())
                        .socle(Socle.T.eyebrow)
                        .foregroundStyle(Socle.C.textMuted)

                    if item.partitions.isEmpty {
                        Text(L("insp.noPartitions"))
                            .socle(Socle.T.meta)
                            .foregroundStyle(Socle.C.textSubtle)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Socle.C.bg, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                            .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))
                    } else {
                        ScrollView {
                            VStack(spacing: 6) {
                                ForEach(item.partitions) { part in
                                    HStack(spacing: 8) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(part.label)
                                                .socle(Socle.T.labelStrong)
                                                .foregroundStyle(Socle.C.textStrong)
                                                .lineLimit(1)
                                            Text(part.detail)
                                                .socle(Socle.T.meta)
                                                .foregroundStyle(Socle.C.textMuted)
                                                .lineLimit(1)
                                        }
                                        Spacer(minLength: 4)
                                        Text(part.sizeText)
                                            .socle(Socle.T.meta)
                                            .monospacedDigit()
                                            .foregroundStyle(Socle.C.text)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(Socle.C.bg, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                                    .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 6)

                // Progression si opération en cours
                if let prog = state.progressValue, state.isWorking {
                    ProgressView(value: prog)
                        .progressViewStyle(.linear)
                        .tint(Socle.C.accent)
                }

                // Actions rapides (bouton pleine largeur + grille 2x2)
                VStack(spacing: 7) {
                    if item.isMounted {
                        Button(L("insp.eject")) {
                            state.eject(item)
                        }
                        .buttonStyle(SocleButtonStyle(.secondary, height: 36))
                    } else {
                        Button(L("insp.mount").uppercased()) {
                            state.mountItem(item)
                        }
                        .buttonStyle(SocleButtonStyle(.primary, height: 36))
                    }

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                        Button(L("insp.openFinder")) {
                            state.revealInFinder(item)
                        }
                        .buttonStyle(SocleButtonStyle(.secondary, height: 34))

                        Button(L("insp.convert")) {
                            state.sendToConvert(item, operation: .convert)
                        }
                        .buttonStyle(SocleButtonStyle(.secondary, height: 34))

                        Button(L("insp.verifySHA")) {
                            state.computeSHA(for: item)
                        }
                        .buttonStyle(SocleButtonStyle(.secondary, height: 34))

                        Button(L("insp.extract")) {
                            state.sendToConvert(item, operation: .extract)
                        }
                        .buttonStyle(SocleButtonStyle(.secondary, height: 34))
                    }
                }
            } else {
                Spacer()
                Text(L("insp.empty"))
                    .socle(Socle.T.body)
                    .foregroundStyle(Socle.C.textMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                Spacer()
            }
        }
        .padding(14)
        .frame(width: 296)
        .frame(maxHeight: .infinity)
        .background(Socle.C.surface)
        .overlay(alignment: .leading) {
            Rectangle().fill(Socle.C.border).frame(width: 1)
        }
    }

    @ViewBuilder
    private func kvRow(_ label: String, value: String, valueColor: Color = Socle.C.textStrong, mono: Bool = false) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .socle(Socle.T.meta)
                .foregroundStyle(Socle.C.textMuted)
            Spacer(minLength: 6)
            Text(value)
                .socle(mono ? Socle.T.monoSm : Socle.T.labelStrong)
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(value)
        }
    }
}
