import mISOCore
import SwiftUI

/// Colonne centrale de la Bibliothèque : recherche à angles droits, liste dense alignée, pied sur une ligne.
struct LibraryView: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(spacing: 10) {
            // Barre d'outils (champ angles droits Socle + Tout éjecter)
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.ui(size: 14, weight: .medium))
                        .foregroundStyle(Socle.C.textMuted)
                    TextField(L("lib.searchPlaceholder"), text: $state.searchQuery)
                        .textFieldStyle(.plain)
                        .ui(Socle.T.body)
                        .foregroundStyle(Socle.C.textStrong)
                    if !state.searchQuery.isEmpty {
                        Button {
                            state.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.ui(size: 14))
                                .foregroundStyle(Socle.C.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 11)
                .frame(minHeight: 34)
                .background(Socle.C.bgSunken)
                .overlay(Rectangle().stroke(Socle.C.border, lineWidth: 1))

                Button {
                    state.ejectAll()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "eject.fill")
                            .font(.ui(size: 12))
                        Text(state.mountedItems.isEmpty ? L("lib.ejectAllEmpty") : L("lib.ejectAll", state.mountedItems.count))
                    }
                }
                .buttonStyle(SocleCompactButtonStyle(height: 34))
                .disabled(state.mountedItems.isEmpty)
            }

            // Liste des images ou état vide
            if state.filteredItems.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(state.filteredItems) { item in
                            DiskImageRowView(
                                item: item,
                                isSelected: state.selectedItem?.id == item.id,
                                onSelect: { state.selectedItemID = item.id },
                                onMount: { state.mountItem(item) },
                                onEject: { state.eject(item) },
                                onPin: { state.togglePin(item) },
                                onReveal: { state.revealInFinder(item) },
                                onConvert: { state.sendToConvert(item, operation: .convert) },
                                onRemove: { state.removeFromLibrary(item) }
                            )
                        }
                    }
                    .padding(.vertical, 1)
                }
            }

            // Pied de liste sur une ligne
            HStack(spacing: 12) {
                Text(footerCountText)
                    .ui(Socle.T.meta)
                    .monospacedDigit()
                    .foregroundStyle(Socle.C.textMuted)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(".ISO · .DMG · .IMG · .CDR · .CUE/.BIN · .MDF · .NRG · .CCD · .ISZ · .VHD · .QCOW2")
                    .ui(Socle.T.meta)
                    .foregroundStyle(Socle.C.textSubtle)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.top, 7)
            .overlay(alignment: .top) {
                Rectangle().fill(Socle.C.border).frame(height: 1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Socle.C.bg)
    }

    private var footerCountText: String {
        let total = state.filteredItems.count
        let mounted = state.filteredItems.filter(\.isMounted).count
        if total == 1 { return L("lib.footerCountOne", mounted) }
        return L("lib.footerCount", total, mounted)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "opticaldisc")
                .font(.ui(size: 36, weight: .light))
                .foregroundStyle(Socle.C.textMuted)
            Text(state.items.isEmpty ? L("lib.emptyTitle") : L("lib.emptyFiltered"))
                .ui(Socle.T.title)
                .foregroundStyle(Socle.C.textStrong)
            if state.items.isEmpty {
                Text(L("lib.emptyHint"))
                    .ui(Socle.T.body)
                    .foregroundStyle(Socle.C.textMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Ligne de la bibliothèque (règle Socle : nom sur 1 ligne, colonnes d'action à largeur fixe, survol sans contour).
private struct DiskImageRowView: View {
    let item: DiskImageItem
    let isSelected: Bool
    let onSelect: () -> Void
    let onMount: () -> Void
    let onEject: () -> Void
    let onPin: () -> Void
    let onReveal: () -> Void
    let onConvert: () -> Void
    let onRemove: () -> Void

    @State private var hovered = false

    var body: some View {
        HStack(spacing: 11) {
            // Tuile format (36 x 36)
            Text(item.format.badgeText)
                .ui(Socle.T.monoSm)
                .fontWeight(.bold)
                .foregroundStyle(tileForeground)
                .frame(width: 36, height: 36)
                .background(Socle.C.control, in: RoundedRectangle(cornerRadius: Socle.M.radius))

            // Nom + sous-ligne
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(item.fileName)
                        .ui(Socle.T.labelStrong)
                        .foregroundStyle(Socle.C.textStrong)
                        .socleRowName(item.fileName)

                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.ui(size: 11))
                            .foregroundStyle(Socle.C.accentText)
                    }
                    if item.isEncrypted {
                        Text(L("lib.encrypted"))
                            .ui(Socle.T.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(Socle.C.warningSoft)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Socle.C.warningBg, in: RoundedRectangle(cornerRadius: 3))
                    }
                }

                Text(subtitleLine)
                    .ui(Socle.T.meta)
                    .foregroundStyle(Socle.C.textMuted)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Taille alignée à droite
            Text(item.sizeText)
                .ui(Socle.T.label)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(Socle.C.text)
                .fixedSize()
                .frame(minWidth: 70, alignment: .trailing)

            // Badge Montée ou bouton Monter (largeur fixe 84 x 30 px)
            Group {
                if item.isMounted {
                    Text(L("lib.mountedBadge"))
                        .ui(Socle.T.label)
                        .fontWeight(.semibold)
                        .foregroundStyle(Socle.C.successSoft)
                        .frame(width: Look.width(84)).frame(minHeight: 30)
                        .background(Socle.C.successBg, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                } else {
                    Button(L("lib.mountBtn"), action: onMount)
                        .buttonStyle(RowMountButtonStyle(rowHighlighted: hovered || isSelected))
                        .frame(width: Look.width(84)).frame(minHeight: 30)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            isSelected ? Socle.C.surfaceSelected : hovered ? Socle.C.surfaceHover : Socle.C.surface,
            in: RoundedRectangle(cornerRadius: Socle.M.radius)
        )
        .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture(count: 2) {
            onSelect()
            if item.isMounted { onReveal() } else { onMount() }
        }
        .onTapGesture(count: 1) {
            onSelect()
        }
        .contextMenu {
            if item.isMounted {
                Button(L("insp.eject"), action: onEject)
                Button(L("insp.openFinder"), action: onReveal)
            } else {
                Button(L("insp.mount"), action: onMount)
                Button(L("lib.revealFinder"), action: onReveal)
            }
            Divider()
            Button(L("insp.convert"), action: onConvert)
            Button(item.isPinned ? L("lib.unpin") : L("lib.pin"), action: onPin)
            Divider()
            Button(L("lib.removeFromList"), role: .destructive, action: onRemove)
        }
    }

    private var tileForeground: Color {
        switch item.format.tileTone {
        case .accent: return Socle.C.accentText
        case .success: return Socle.C.successSoft
        case .warning: return Socle.C.warningSoft
        case .neutral: return Socle.C.textStrong
        }
    }

    private var subtitleLine: String {
        if let mp = item.mountPoint, item.isMounted {
            return "\(item.fileSystem) · \(mp)"
        }
        if !item.note.isEmpty {
            return "\(item.fileSystem) · \(item.note)"
        }
        return item.fileSystem
    }
}

/// Bouton « Monter » sur une ligne : garde un contraste net même lorsque la ligne est survolée ou sélectionnée.
private struct RowMountButtonStyle: ButtonStyle {
    let rowHighlighted: Bool
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .ui(Socle.T.button)
            .foregroundStyle(Socle.C.textStrong)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(bg(pressed: configuration.isPressed), in: RoundedRectangle(cornerRadius: Socle.M.radius))
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
    }

    private func bg(pressed: Bool) -> Color {
        if pressed { return Socle.C.controlPressed }
        if hovered { return Socle.C.controlStrong }
        return rowHighlighted ? Socle.C.controlHover : Socle.C.control
    }
}
