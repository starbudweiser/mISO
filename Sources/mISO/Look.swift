// Réglages de lecture de Socle : « Police très lisible » (Atkinson Hyperlegible Next, OFL), « Taille du texte »
// (textes seuls) et taille de toute l'interface. Socle.swift étant généré, ses styles sont repris ici par `.ui(…)`.
import AppKit
import CoreText
import SwiftUI

enum Look {
    static let family = "Atkinson Hyperlegible Next"
    static let textSizes: [Double] = [1, 1.15, 1.3, 1.5]
    nonisolated(unsafe) static var legible = false
    nonisolated(unsafe) static var textScale: CGFloat = 1
    /// Largeur des colonnes et champs qui portent du texte : elle suit un peu le texte agrandi.
    static func width(_ w: CGFloat) -> CGFloat { (w * max(1, min(textScale, 1.3) * 0.92)).rounded() }

    private static let registered: Bool = {
        guard let url = Bundle.main.url(forResource: "AtkinsonHyperlegibleNext", withExtension: "ttf", subdirectory: "Fonts") else { return false }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return NSFontManager.shared.availableMembers(ofFontFamily: family)?.isEmpty == false
    }()

    /// La police du système reste en place si l'autre ne peut pas être chargée.
    static func apply(legible on: Bool, textScale scale: Double) {
        legible = on && registered
        textScale = CGFloat(scale)
    }

    static func ns(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let s = size * textScale
        let system = NSFont.systemFont(ofSize: s, weight: weight)
        guard legible else { return system }
        let d = NSFontDescriptor(fontAttributes: [.family: family, .traits: [NSFontDescriptor.TraitKey.weight: weight]])
        return NSFont(descriptor: d, size: s) ?? system
    }
}

extension Font {
    static func ui(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let s = size * Look.textScale
        guard Look.legible, design == .default else { return .system(size: s, weight: weight, design: design) }
        return .custom(Look.family, fixedSize: s).weight(weight)
    }
}

extension View {
    /// Style typographique Socle, avec la police et la taille du texte choisies.
    func ui(_ style: Socle.TextStyle) -> some View {
        font(.ui(size: style.pointSize, weight: style.weight, design: style.mono ? .monospaced : .default))
            .tracking(style.tracking * style.pointSize * Look.textScale)
    }
}

/// Choix à niveaux (`SocleSegmented`) dont le texte suit les réglages de lecture.
struct LookSegmented<Value: Hashable>: View {
    let options: [Value]
    let selection: Value
    let label: (Value) -> String
    var disabled: (Value) -> Bool = { _ in false }
    var disabledHelp = ""
    let onSelect: (Value) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let on = option == selection, off = disabled(option)
                Button { onSelect(option) } label: {
                    Text(label(option)).ui(Socle.T.label)
                        .padding(.horizontal, Socle.M.space2_5).frame(minHeight: 26)
                        .foregroundStyle(on ? Socle.C.onAccentFill : Socle.C.textMuted)
                        .background(on ? Socle.C.accentFill : Color.clear, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(off)
                .opacity(off ? Socle.M.opacityDisabled : 1)
                .help(off ? disabledHelp : "")
            }
        }
        .padding(2)
        .background(Socle.C.bgSunken, in: RoundedRectangle(cornerRadius: Socle.M.radius))
        .fixedSize()
    }
}

@MainActor
final class LookPrefs: ObservableObject {
    static let shared = LookPrefs()
    static let mainBase = NSSize(width: 1180, height: 700)
    static let mainMinimum = NSSize(width: 1080, height: 640)

    @Published var legible: Bool { didSet { save(legible, "miso.legible") } }
    @Published var textSize: Double { didSet { save(textSize, "miso.textSize") } }
    /// Taille voulue (enregistrée) et taille réellement tenable sur l'écran.
    @Published private(set) var zoom: Double = 1
    private var wanted: Double
    weak var window: NSWindow?

    private init() {
        let d = UserDefaults.standard, env = ProcessInfo.processInfo.environment   // MISO_* : captures d'essai
        legible = env["MISO_LEGIBLE"] != nil || d.bool(forKey: "miso.legible")
        textSize = env["MISO_TEXT"].flatMap(Double.init) ?? d.object(forKey: "miso.textSize") as? Double ?? 1
        wanted = env["MISO_ZOOM"].flatMap(Double.init) ?? d.object(forKey: "miso.zoom") as? Double ?? 1
        zoom = InterfaceZoom.fitting(wanted, in: area, base: Self.mainMinimum)
        Look.apply(legible: legible, textScale: textSize)
    }

    private var area: NSSize { (window?.screen ?? NSScreen.main)?.visibleFrame.size ?? Self.mainBase }
    var available: [Double] { InterfaceZoom.available(in: area, base: Self.mainMinimum) }
    var key: String { "\(legible)-\(textSize)" }

    private func save(_ value: Any, _ key: String) {
        UserDefaults.standard.set(value, forKey: key)
        Look.apply(legible: legible, textScale: textSize)
    }

    func setZoom(_ level: Double) {
        wanted = level
        UserDefaults.standard.set(level, forKey: "miso.zoom")
        let old = zoom
        zoom = InterfaceZoom.fitting(level, in: area, base: Self.mainMinimum)
        guard zoom != old, let window else { return }
        InterfaceZoom.resize(window, to: CGFloat(zoom), base: Self.mainMinimum)
    }

    func step(_ s: Int) { setZoom(InterfaceZoom.next(from: zoom, step: s, in: available)) }
}

/// Contenu d'une fenêtre à la taille choisie, reconstruit quand la police ou la taille du texte change.
struct LookRoot<Content: View>: View {
    @ObservedObject private var prefs = LookPrefs.shared
    @ViewBuilder let content: () -> Content
    var body: some View {
        ZoomedContent(zoom: CGFloat(prefs.zoom)) {
            content().font(.ui(size: 13)).id("\(prefs.legible)-\(prefs.textSize)")
        }
    }
}

/// Bouton plat Socle (`SocleButtonStyle`) dont le libellé suit les réglages de lecture.
struct LookButtonStyle: ButtonStyle {
    let variant: SocleButtonStyle.Variant
    var height: CGFloat

    init(_ variant: SocleButtonStyle.Variant, height: CGFloat = Socle.M.sizeControlLg) {
        self.variant = variant
        self.height = height
    }

    func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration, variant: variant, height: height)
    }

    private struct Styled: View {
        let configuration: Configuration
        let variant: SocleButtonStyle.Variant
        let height: CGFloat
        @Environment(\.isEnabled) private var enabled
        @State private var hover = false

        var body: some View {
            configuration.label
                .multilineTextAlignment(.center)
                .ui(variant == .action ? Socle.T.buttonLg : (variant == .primary ? Socle.T.buttonFlow : Socle.T.button))
                .foregroundStyle(variant == .primary ? Socle.C.onAccentFill : variant == .action ? Socle.C.onAction : Socle.C.textStrong)
                .padding(.horizontal, Socle.M.space4)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(background, in: RoundedRectangle(cornerRadius: Socle.M.radius))
                .contentShape(Rectangle())
                .opacity(enabled ? 1 : Socle.M.opacityDisabled)
                .onHover { hover = $0 }
                .animation(.easeOut(duration: 0.15), value: hover)
        }

        private var background: Color {
            let pressed = configuration.isPressed && enabled
            let hovered = hover && enabled
            switch variant {
            case .primary: return pressed ? Socle.C.accentFillPressed : hovered ? Socle.C.accentFillHover : Socle.C.accentFill
            case .action: return pressed ? Socle.C.actionPressed : hovered ? Socle.C.actionHover : Socle.C.action
            case .secondary: return pressed ? Socle.C.controlPressed : hovered ? Socle.C.controlHover : Socle.C.control
            case .tertiary: return pressed ? Socle.C.controlPressed : hovered ? Socle.C.controlStrong : .clear
            }
        }
    }
}

extension View {
    /// Colonne qui défile quand le texte agrandi ne tient plus dans la hauteur ; sinon elle la remplit comme avant.
    func scrollWhenTall() -> some View {
        GeometryReader { g in
            ScrollView {
                self.frame(minHeight: g.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}
