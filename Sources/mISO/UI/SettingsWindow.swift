import AppKit
import mISOCore
import SwiftUI

/// Contrôleur de la fenêtre Réglages (Socle standard, fond `bg`, cartes `surface`, centrée sur la fenêtre principale).
@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    func show(silent: Bool = false) {
        if window == nil {
            let view = SettingsView(state: AppState.shared)
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 785), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = L("set.title")
            w.isReleasedWhenClosed = false
            w.applyAppBackground()
            let hosting = NSHostingView(rootView: view)
            hosting.sizingOptions = []
            hosting.frame = NSRect(x: 0, y: 0, width: 700, height: 785)
            hosting.autoresizingMask = [.width, .height]
            w.contentView = hosting
            w.setContentSize(NSSize(width: 700, height: 785))
            window = w
        }
        guard let window else { return }
        window.title = L("set.title")
        window.applyAppBackground()
        AppState.shared.refreshEngines()
        window.updaterCenter()
        window.presentSocle(silent: silent)
    }

    var currentWindow: NSWindow? { window }
}

struct SettingsView: View {
    @ObservedObject var state: AppState
    @ObservedObject private var updater = UpdateEngine.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 1. Général et apparence
                settingsGroup(title: L("set.general")) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("set.presence")).socle(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                            Text(L("set.presenceDesc")).socle(Socle.T.meta).foregroundStyle(Socle.C.textMuted)
                        }
                        Spacer()
                        SocleSegmented(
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
                        Text(L("set.theme")).socle(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                        Spacer()
                        SocleSegmented(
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

                    HStack {
                        Text(L("set.language")).socle(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                        Spacer()
                        Picker("", selection: $state.languageOverride) {
                            Text(L("set.lang.system")).tag("system")
                            Text("Français").tag("fr")
                            Text("English").tag("en")
                            Text("Español").tag("es")
                            Text("Italiano").tag("it")
                        }
                        .labelsHidden()
                        .frame(width: 190)
                    }
                }

                // 2. Intégration Finder & montage
                settingsGroup(title: L("set.finderSection")) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("set.finderExt")).socle(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                            Text(L("set.finderExtDesc")).socle(Socle.T.meta).foregroundStyle(Socle.C.textMuted)
                        }
                        Spacer()
                        HStack(spacing: 8) {
                            Text(state.finderExtensionActive ? "✓ \(L("set.active"))" : L("set.inactive"))
                                .socle(Socle.T.meta)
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
                            Text(L("set.service")).socle(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                            Text(L("set.serviceDesc")).socle(Socle.T.meta).foregroundStyle(Socle.C.textMuted)
                        }
                        Spacer()
                        Text("✓ \(L("set.registered"))")
                            .socle(Socle.T.meta)
                            .fontWeight(.semibold)
                            .foregroundStyle(Socle.C.successSoft)
                            .fixedSize()
                    }

                    SocleCheckbox(label: L("set.openInFinder"), isOn: $state.openInFinderAfterMount)

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("set.cacheTitle")).socle(Socle.T.labelStrong).foregroundStyle(Socle.C.textStrong)
                            Text(L("set.cacheUsed", Formatters.byteString(state.cacheSizeBytes), state.store.abbreviatedCachePath))
                                .socle(Socle.T.meta)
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
                                    .socle(Socle.T.meta)
                                    .foregroundStyle(Socle.C.text)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer(minLength: 4)
                                Text(engineBadge(eng))
                                    .socle(Socle.T.meta)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(eng.isAvailable ? Socle.C.successSoft : Socle.C.textMuted)
                                    .fixedSize()
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 34)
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
                            .socle(Socle.T.meta)
                            .foregroundStyle(Socle.C.textMuted)
                            .padding(.leading, 26)
                    }

                    HStack {
                        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
                        let bld = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
                        Text(L("upd.installedVersion", "\(ver) (\(bld))"))
                            .socle(Socle.T.body)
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
        .frame(width: 700, height: 785)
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
                .socle(Socle.T.title)
                .foregroundStyle(Socle.C.textStrong)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Socle.C.surface, in: RoundedRectangle(cornerRadius: Socle.M.radius))
        .overlay(RoundedRectangle(cornerRadius: Socle.M.radius).stroke(Socle.C.border, lineWidth: 1))
    }
}
