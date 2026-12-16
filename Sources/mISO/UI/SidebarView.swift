import mISOCore
import SwiftUI
import UniformTypeIdentifiers

/// Colonne gauche (256 px) : filigrane 5 %, navigation, grille 2x2 de familles, zone de dépôt et CTA ambre.
struct SidebarView: View {
    @ObservedObject var state: AppState
    @State private var isDropTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Navigation
            VStack(alignment: .leading, spacing: 6) {
                Text(L("side.diskImages").uppercased())
                    .ui(Socle.T.eyebrow)
                    .foregroundStyle(Socle.C.textMuted)

                VStack(spacing: 3) {
                    navRow(.all, icon: "opticaldisc", title: L("side.all"), count: state.items.count, accentCount: false)
                    navRow(.mounted, icon: "eject.circle", title: L("side.mounted"), count: state.mountedItems.count, accentCount: true)
                    navRow(.pinned, icon: "pin", title: L("side.pinned"), count: state.items.filter(\.isPinned).count, accentCount: false)
                    navRow(.recent, icon: "clock", title: L("side.recent"), count: recentCount, accentCount: false)
                }
            }

            // Familles de formats : grille symétrique 2x2 (aucune ligne orpheline)
            VStack(alignment: .leading, spacing: 6) {
                Text(L("side.families").uppercased())
                    .ui(Socle.T.eyebrow)
                    .foregroundStyle(Socle.C.textMuted)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    familyPill(.iso, title: L("side.fam.iso"))
                    familyPill(.dmg, title: L("side.fam.dmg"))
                    familyPill(.cue, title: L("side.fam.cue"))
                    familyPill(.vm, title: L("side.fam.vm"))
                }
            }

            Spacer(minLength: 8)

            // Zone de dépôt rapide
            VStack(spacing: 6) {
                Image(systemName: "opticaldisc.fill")
                    .font(.ui(size: 20, weight: .medium))
                    .foregroundStyle(Socle.C.accentText)
                Text(L("side.dropTitle"))
                    .ui(Socle.T.labelStrong)
                    .foregroundStyle(Socle.C.textStrong)
                    .multilineTextAlignment(.center)
                Text(L("side.dropHint"))
                    .ui(Socle.T.meta)
                    .foregroundStyle(Socle.C.textMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(14)
            .background(isDropTargeted ? Socle.C.surfaceHover : Socle.C.bgInset, in: RoundedRectangle(cornerRadius: Socle.M.radiusMd))
            .overlay(
                RoundedRectangle(cornerRadius: Socle.M.radiusMd)
                    .strokeBorder(
                        isDropTargeted ? Socle.C.accent : Socle.C.borderStrong,
                        style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])
                    )
            )
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                loadDroppedURLs(providers) { urls in
                    state.handleDroppedOrOpenedURLs(urls, autoMount: true)
                }
                return true
            }

            // Actions latérales (bouton ambre unique par écran + bouton secondaire)
            VStack(spacing: 8) {
                Button(L("side.createCTA")) {
                    state.activeTab = .create
                }
                .buttonStyle(LookButtonStyle(.action, height: 38))

                Button(L("side.mountFile")) {
                    state.openMountFilePanel()
                }
                .buttonStyle(LookButtonStyle(.secondary, height: 34))
            }
        }
        .padding(12)
        .scrollWhenTall()
        .frame(width: Look.width(256))
        .frame(maxHeight: .infinity)
        .socleWatermark { DiscWatermarkMark() }
        .background(Socle.C.surface)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Socle.C.border).frame(width: 1)
        }
    }

    private var recentCount: Int {
        let cutoff = Date().addingTimeInterval(-30 * 86400)
        return state.items.filter { ($0.lastMountedAt ?? $0.addedAt) >= cutoff }.count
    }

    @ViewBuilder
    private func navRow(_ filter: SidebarFilter, icon: String, title: String, count: Int, accentCount: Bool) -> some View {
        let selected = state.sidebarFilter == filter
        Button {
            state.sidebarFilter = filter
        } label: {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.ui(size: 15, weight: .medium))
                    .foregroundStyle(selected ? Socle.C.accentText : Socle.C.textMuted)
                    .frame(width: 18)
                Text(title)
                    .ui(selected ? Socle.T.labelStrong : Socle.T.label)
                    .foregroundStyle(selected ? Socle.C.textStrong : Socle.C.text)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(count)")
                    .ui(Socle.T.monoSm)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(accentCount && count > 0 ? Socle.C.successSoft : Socle.C.textMuted)
                    .padding(.horizontal, 7)
                    .frame(minWidth: 24, minHeight: 20)
                    .background(
                        accentCount && count > 0 ? Socle.C.successBg : Socle.C.control,
                        in: RoundedRectangle(cornerRadius: Socle.M.radius)
                    )
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 34)
            .background(selected ? Socle.C.surfaceSelected : Color.clear, in: RoundedRectangle(cornerRadius: Socle.M.radius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func familyPill(_ family: FormatFamily, title: String) -> some View {
        let on = state.activeFamily == family
        Button {
            state.activeFamily = on ? nil : family
        } label: {
            Text(title)
                .ui(Socle.T.label)
                .fontWeight(on ? .semibold : .medium)
                .foregroundStyle(on ? Socle.C.onAccentFill : Socle.C.text)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(on ? Socle.C.accentFill : Socle.C.control, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Utilitaire commun pour extraire les URLs de fichiers glissés-déposés.
func loadDroppedURLs(_ providers: [NSItemProvider], completion: @escaping @MainActor ([URL]) -> Void) {
    let group = DispatchGroup()
    var collected: [URL] = []
    let lock = NSLock()

    for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
        group.enter()
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            defer { group.leave() }
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else if let direct = item as? URL {
                url = direct
            } else {
                url = nil
            }
            if let url {
                lock.lock()
                collected.append(url)
                lock.unlock()
            }
        }
    }

    group.notify(queue: .main) {
        MainActor.assumeIsolated {
            completion(collected)
        }
    }
}
