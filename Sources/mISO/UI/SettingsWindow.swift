import AppKit
import Combine
import mISOCore
import SwiftUI

/// Contrôleur de la fenêtre Réglages (Socle standard, fond `bg`, cartes `surface`, centrée sur la fenêtre principale).
@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?
    private var zoomWatch: AnyCancellable?

    func show(silent: Bool = false) {
        if window == nil {
            let w = ZoomableWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 785), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            let hosting = NSHostingView(rootView: LookRoot { SettingsView(state: AppState.shared) })
            hosting.sizingOptions = []
            hosting.autoresizingMask = [.width, .height]
            w.contentView = hosting
            window = w
            zoomWatch = LookPrefs.shared.$zoom.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] z in self?.fit(CGFloat(z)) }
        }
        guard let window else { return }
        window.title = L("set.title")
        window.applyAppBackground()
        fit(CGFloat(LookPrefs.shared.zoom))
        AppState.shared.refreshEngines()
        window.updaterCenter()
        window.presentSocle(silent: silent)
    }

    private func fit(_ z: CGFloat) {
        guard let window else { return }
        let area = (window.screen ?? NSScreen.main)?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
        let top = NSPoint(x: window.frame.minX, y: window.frame.maxY)
        window.setContentSize(NSSize(width: (700 * z).rounded(), height: min((785 * z).rounded(), area.height - 40)))
        window.setFrameTopLeftPoint(top)
    }

    var currentWindow: NSWindow? { window }
}

struct SettingsView: View {
    @ObservedObject var state: AppState
    @ObservedObject private var updater = UpdateEngine.shared
    @ObservedObject private var look = LookPrefs.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 1. Général et apparence
                settingsGroup(title: L("set.general")) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("set.presence")).ui(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                            Text(L("set.presenceDesc")).ui(Socle.T.meta).foregroundStyle(Socle.C.textMuted)
                        }
                        Spacer()
                        LookSegmented(
                            options: PresenceMode.allCases,
                            selection: state.presenceMode,
                            label: { mode in
                                switch mode {
                                case .both: return L("set.presence.both")
                                case .dockOnly: return L("set.presence.dock")
                                case .menuBarOnly: return L("set.presence.menubar")
                                }
                            },
                            onSelect: { state.presenceMode = $0 }
                        )
                    }

                    HStack {
                        Text(L("set.theme")).ui(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                        Spacer()
                        LookSegmented(
                            options: AppThemeChoice.allCases,
                            selection: state.themeChoice,
                            label: { choice in
                                switch choice {
                                case .dark: return L("set.theme.dark")
                                case .light: return L("set.theme.light")
                                case .system: return L("set.theme.system")
                                }
                            },
                            onSelect: { state.themeChoice = $0 }
                        )
                    }

                    SocleCheckbox(label: L("look.legible"), isOn: $look.legible)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("look.textSize")).ui(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                        LookSegmented(options: Look.textSizes, selection: look.textSize, label: InterfaceZoom.label) { look.textSize = $0 }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("look.size")).ui(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                        LookSegmented(options: InterfaceZoom.levels, selection: look.zoom, label: InterfaceZoom.label,
                                      disabled: { !look.available.contains($0) }, disabledHelp: L("look.sizeTooBig")) { look.setZoom($0) }
                    }

                    HStack {
                        Text(L("set.language")).ui(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                        Spacer()
                        Picker("", selection: $state.languageOverride) {
                            Text(L("set.lang.system")).tag("system")
                            Text("Français").tag("fr")
                            Text("English").tag("en")
                            Text("Español").tag("es")
                            Text("Italiano").tag("it")
                        }
                        .labelsHidden()
                        .frame(width: Look.width(190))
                    }
                }

                // 2. Intégration Finder & montage
                settingsGroup(title: L("set.finderSection")) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("set.finderExt")).ui(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                            Text(L("set.finderExtDesc")).ui(Socle.T.meta).foregroundStyle(Socle.C.textMuted)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Text(state.finderExtensionActive ? "✓ \(L("set.active"))" : L("set.inactive"))
                                .ui(Socle.T.meta)
                                .fontWeight(.semibold)
                                .foregroundStyle(state.finderExtensionActive ? Socle.C.successSoft : Socle.C.warningSoft)
                                .fixedSize()
                            Button(L("set.openExtensions")) {
                                state.openFinderExtensionsSettings()
                            }
                            .buttonStyle(SocleCompactButtonStyle(height: 30))
                        }
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("set.service")).ui(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                            Text(L("set.serviceDesc")).ui(Socle.T.meta).foregroundStyle(Socle.C.textMuted)
                        }
                        Spacer()
                        Text("✓ \(L("set.registered"))")
                            .ui(Socle.T.meta)
                            .fontWeight(.semibold)
                            .foregroundStyle(Socle.C.successSoft)
                            .fixedSize()
                    }

                    SocleCheckbox(label: L("set.openInFinder"), isOn: $state.openInFinderAfterMount)

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("set.cacheTitle")).ui(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                            Text(L("set.cacheUsed", Formatters.byteString(state.cacheSizeBytes), state.store.abbreviatedCachePath))
                                .ui(Socle.T.meta)
                                .foregroundStyle(Socle.C.textMuted)
                        }
                        Spacer()
                        Button(L("set.clearCache")) { state.clearCache() }
                            .buttonStyle(SocleCompactButtonStyle(height: 30))
                    }
                }

                // 3. Moteurs de formats détectés
                settingsGroup(title: L("set.engines")) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(state.engines) { eng in
                            HStack(spacing: 8) {
                                Text(eng.name)
                                    .ui(Socle.T.meta)
                                    .foregroundStyle(Socle.C.text)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer(minLength: 4)
                                Text(engineBadge(eng))
                                    .ui(Socle.T.meta)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(eng.isAvailable ? Socle.C.successSoft : Socle.C.textMuted)
                                    .fixedSize()
                            }
                            .padding(.horizontal, 10)
                            .frame(minHeight: 34)
                            .background(Socle.C.bg, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                            .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))
                        }
                    }
                }

                // 4. Mises à jour (clés upd.*, modèle mBACKUP)
                settingsGroup(title: L("upd.section")) {
                    VStack(alignment: .leading, spacing: 2) {
                        SocleCheckbox(label: L("upd.autoInstall"), isOn: $state.autoInstallUpdates)
                        Text(L("upd.autoInstallDesc"))
                            .ui(Socle.T.meta)
                            .foregroundStyle(Socle.C.textMuted)
                            .padding(.leading, 26)
                    }

                    HStack {
                        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
                        let bld = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
                        Text(L("upd.installedVersion", "\(ver) (\(bld))"))
                            .ui(Socle.T.body)
                            .foregroundStyle(Socle.C.textMuted)
                        Spacer()
                        Button(L("upd.checkNow")) {
                            UpdateEngine.shared.checkNow()
                        }
                        .buttonStyle(SocleCompactButtonStyle(height: 32))
                        .disabled(updater.isBusy)
                    }
                }
            }
            .padding(20)
        }
        .background(Socle.C.bg)
    }

    private func engineBadge(_ eng: ExternalEngineInfo) -> String {
        if eng.builtIn { return "✓ \(L("set.eng.builtin"))" }
        if eng.path != nil { return "✓ \(L("set.eng.detected"))" }
        return L("set.eng.optional")
    }

    @ViewBuilder
    private func settingsGroup<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title)
                .ui(Socle.T.title)
                .foregroundStyle(Socle.C.textStrong)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Socle.C.surface, in: RoundedRectangle(cornerRadius: Socle.M.radius))
        .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))
    }
}
