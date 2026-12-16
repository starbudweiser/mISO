// MODÈLE (Socle) : haut de fenêtre par défaut, « bandeau de titre » (« Mix 2 », hdCLEANER, 01/12/2026).
// Mise en place :
//   1. window.styleMask = [.titled, .closable, .miniaturizable, .resizable] ; window.title = "<Appli>" ; WindowChrome.apply(window)
//   2. délégué de la fenêtre : WindowChrome.placeButtons(window) après l'affichage (DispatchQueue.main.async), dans
//      windowDidResize, windowDidBecomeKey, windowDidResignKey et windowDidExitFullScreen
//   3. vue racine : VStack(spacing: 0) { TitleBand(name: "mAPP") ; colonnes avec marges space-3 }
//      .ignoresSafeArea(.container, edges: .top)
//   4. en tête de la colonne de contenu : PageHeader(title:subtitle:) { actions de la page }, boutons
//      SocleButtonStyle(.primary / .action, height: WindowChrome.buttonHeight)
// Le bandeau ne porte que le nom : les actions sont face au titre de page, alignées à droite.
import AppKit
import SwiftUI

@MainActor
enum WindowChrome {
    static let barHeight: CGFloat = 52
    /// Distance entre le bord gauche de la fenêtre et le nom de l'appli.
    static let nameX: CGFloat = 104
    /// Hauteur des boutons d'action de la page.
    static let buttonHeight: CGFloat = 28
    /// Taille de l'interface choisie dans l'appli (1 : normale). Le bandeau est alors dessiné à cette échelle.
    static var scale: CGFloat = 1
    /// Hauteur du bandeau à l'écran.
    private static var shownHeight: CGFloat { barHeight * scale }

    static func apply(_ window: NSWindow) {
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden // le titre reste défini (Mission Control, menu Fenêtre)
        window.titlebarSeparatorStyle = .none
        watch(window)
    }

    /// Un changement de thème ou de titre remet la barre à 32 px sans prévenir le délégué, boutons à cheval sur le
    /// haut de la fenêtre : on surveille le cadre de la barre et on les replace.
    private static func watch(_ window: NSWindow) {
        guard let container = window.standardWindowButton(.closeButton)?.superview?.superview else { return }
        container.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: container, queue: nil) { [weak window, weak container] _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if let window, let container, abs(container.frame.height - shownHeight) > 0.5 { placeButtons(window) }
                }
            }
        }
    }

    /// macOS replace les boutons à chaque redimensionnement ou changement de focus : à rappeler après chacun.
    /// Pas de NSToolbar vide : sous macOS 27, elle recouvre le contenu SwiftUI.
    static func placeButtons(_ window: NSWindow) {
        guard !window.styleMask.contains(.fullScreen), let close = window.standardWindowButton(.closeButton),
              let container = close.superview?.superview else { return }
        container.frame = NSRect(x: 0, y: window.frame.height - shownHeight, width: window.frame.width, height: shownHeight)
        close.superview?.frame = container.bounds
        for (i, kind) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
            guard let button = window.standardWindowButton(kind) else { continue }
            button.setFrameOrigin(NSPoint(x: 20 + CGFloat(i) * 23, y: (shownHeight - button.frame.height) / 2))
        }
    }
}

/// Zones vides du bandeau : elles déplacent la fenêtre (double-clic : agrandir), comme une barre de titre.
struct WindowDragArea: NSViewRepresentable {
    final class Handle: NSView {
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 { window?.performZoom(nil) } else { window?.performDrag(with: event) }
        }
    }

    func makeNSView(context: Context) -> NSView { Handle() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// Bandeau du haut : nom de l'appli (minuscule colorée, par `Socle.brand`) à droite des boutons de fenêtre.
struct TitleBand: View {
    let name: String

    var body: some View {
        Text(branded: name).font(.system(size: 15, weight: .bold)).foregroundStyle(Socle.C.textStrong)
            .allowsHitTesting(false)
            .padding(.leading, WindowChrome.nameX)
            .frame(maxWidth: .infinity, minHeight: WindowChrome.barHeight, maxHeight: WindowChrome.barHeight, alignment: .leading)
            .background(WindowDragArea())
            .background(Socle.C.surfaceRaised)
            .overlay(alignment: .bottom) { Rectangle().fill(Socle.C.border).frame(height: 1).allowsHitTesting(false) }
    }
}

/// Titre de page et sous-titre, avec les actions de la page face au titre, alignées à droite.
struct PageHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // En surimpression : les boutons (28 px) restent centrés sur le titre sans déplacer le sous-titre.
            Text(title).socle(Socle.T.heading).foregroundStyle(Socle.C.textStrong)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .trailing) { HStack(spacing: Socle.M.space2) { actions }.fixedSize() }
            Text(subtitle).socle(Socle.T.meta).foregroundStyle(Socle.C.textMuted).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .topLeading)
    }
}
