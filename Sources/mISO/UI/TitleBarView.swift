import AppKit
import mISOCore
import SwiftUI

/// Motif disque vectoriel réutilisé pour le filigrane 5 % de la barre latérale (règle Socle).
struct DiscWatermarkMark: View {
    var body: some View {
        ZStack {
            Circle().strokeBorder(lineWidth: 14)
            Circle().strokeBorder(lineWidth: 10).padding(82)
            Circle()
                .trim(from: 0.72, to: 0.98)
                .stroke(style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .padding(44)
        }
        .padding(16)
    }
}

/// Barre supérieure Socle (48 px, alignée avec les boutons de fenêtre, boutons 32 px, icônes 16 px).
struct TitleBarView: View {
    @ObservedObject var state: AppState
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            // Espace réservé aux 3 boutons de fenêtre (aucun chevauchement)
            Color.clear.frame(width: 92, height: 1)

            Text(branded: Brand.name)
                .font(.ui(size: 16, weight: .bold))
                .tracking(0.3)
                .foregroundStyle(Socle.C.textStrong)

            // Sélecteur de vue (Bibliothèque / Créer / Convertir)
            HStack(spacing: 2) {
                tabButton(.library, title: L("nav.library"))
                tabButton(.create, title: L("nav.create"))
                tabButton(.convert, title: L("nav.convert"))
            }
            .padding(3)
            .background(Socle.C.bgSunken, in: RoundedRectangle(cornerRadius: Socle.M.radius))
            .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))
            .padding(.leading, 8)

            Spacer(minLength: 12)

            // Statut des volumes montés
            HStack(spacing: 7) {
                Circle()
                    .fill(state.mountedItems.isEmpty ? Socle.C.textSubtle : Socle.C.success)
                    .frame(width: 8, height: 8)
                Text(state.mountedSummaryText)
                    .ui(Socle.T.label)
                    .monospacedDigit()
                    .foregroundStyle(Socle.C.textMuted)
            }
            .padding(.horizontal, 11)
            .frame(minHeight: 32)
            .background(Socle.C.bgSunken, in: RoundedRectangle(cornerRadius: Socle.M.radius))
            .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))

            // Bouton Ouvrir… (hauteur 32 px)
            Button {
                state.openMountFilePanel()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder.badge.plus")
                        .font(.ui(size: 14, weight: .medium))
                    Text(L("bar.open"))
                }
            }
            .buttonStyle(SocleCompactButtonStyle(height: 32))

            // Bouton Réglages (32 x 32 px, icône 16 px bien lisible)
            Button(action: onOpenSettings) {
                Image(systemName: "slider.horizontal.3")
                    .font(.ui(size: 16, weight: .medium))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(SocleIconButtonStyle(size: 32))
            .help(L("bar.settings"))
        }
        .padding(.trailing, 16)
        .frame(height: WindowChrome.barHeight)
        .background(WindowDragArea())
        .background(Socle.C.surfaceRaised)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Socle.C.border).frame(height: 1)
        }
    }

    @ViewBuilder
    private func tabButton(_ tab: MainTab, title: String) -> some View {
        let on = state.activeTab == tab
        Button {
            state.activeTab = tab
        } label: {
            Text(title)
                .ui(Socle.T.label)
                .fontWeight(on ? .semibold : .medium)
                .foregroundStyle(on ? Socle.C.onAccentFill : Socle.C.textMuted)
                .padding(.horizontal, 13)
                .frame(minHeight: 26)
                .background(on ? Socle.C.accentFill : Color.clear, in: RoundedRectangle(cornerRadius: 3))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Bouton secondaire Socle à largeur adaptée au contenu (hauteur 32 px par défaut).
struct SocleCompactButtonStyle: ButtonStyle {
    var height: CGFloat = Socle.M.sizeControl
    var horizontalPadding: CGFloat = 12
    var tone: Tone = .secondary

    enum Tone { case secondary, primary }

    func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, height: height, horizontalPadding: horizontalPadding, tone: tone)
    }

    private struct BodyView: View {
        let configuration: Configuration
        let height: CGFloat
        let horizontalPadding: CGFloat
        let tone: Tone
        @Environment(\.isEnabled) private var enabled
        @State private var hovered = false

        var body: some View {
            configuration.label
                .ui(Socle.T.button)
                .foregroundStyle(tone == .primary ? Socle.C.onAccentFill : Socle.C.textStrong)
                .padding(.horizontal, horizontalPadding)
                .frame(minHeight: height)
                .background(bg, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                .contentShape(Rectangle())
                .opacity(enabled ? 1 : Socle.M.opacityDisabled)
                .onHover { hovered = $0 }
                .animation(.easeOut(duration: 0.14), value: hovered)
        }

        private var bg: Color {
            let p = configuration.isPressed && enabled
            let h = hovered && enabled
            switch tone {
            case .secondary: return p ? Socle.C.controlPressed : h ? Socle.C.controlHover : Socle.C.control
            case .primary: return p ? Socle.C.accentFillPressed : h ? Socle.C.accentFillHover : Socle.C.accentFill
            }
        }
    }
}

/// Bouton icône carré Socle (32 x 32 px minimum, zéro icône minuscule).
struct SocleIconButtonStyle: ButtonStyle {
    var size: CGFloat = 32

    func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration, size: size)
    }

    private struct BodyView: View {
        let configuration: Configuration
        let size: CGFloat
        @State private var hovered = false

        var body: some View {
            configuration.label
                .foregroundStyle(Socle.C.textStrong)
                .frame(width: size, height: size)
                .background(
                    configuration.isPressed ? Socle.C.controlPressed : hovered ? Socle.C.controlHover : Socle.C.control,
                    in: RoundedRectangle(cornerRadius: Socle.M.radius)
                )
                .contentShape(Rectangle())
                .onHover { hovered = $0 }
                .animation(.easeOut(duration: 0.14), value: hovered)
        }
    }
}
