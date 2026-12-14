import AppKit
import SwiftUI

/// Couleur de marque de mISO (cyan disque optique, contrastée en sombre et en clair sable).
enum Brand {
    static let name = "mISO"

    static let color: Color = Socle.dynamic(
        dark: (0x38 / 255.0, 0xbd / 255.0, 0xf8 / 255.0, 1.0),
        light: (0x0e / 255.0, 0x74 / 255.0, 0x90 / 255.0, 1.0)
    )

    static let nsColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .aqua
            ? NSColor(srgbRed: 0x0e / 255.0, green: 0x74 / 255.0, blue: 0x90 / 255.0, alpha: 1.0)
            : NSColor(srgbRed: 0x38 / 255.0, green: 0xbd / 255.0, blue: 0xf8 / 255.0, alpha: 1.0)
    }

    static func colored(_ attr: NSAttributedString) -> NSAttributedString {
        let out = NSMutableAttributedString(attributedString: attr)
        let str = out.string as NSString
        var searchRange = NSRange(location: 0, length: str.length)
        while true {
            let found = str.range(of: name, options: [], range: searchRange)
            if found.location == NSNotFound { break }
            let mRange = NSRange(location: found.location, length: 1) // le « m » minuscule
            out.addAttribute(.foregroundColor, value: nsColor, range: mRange)
            let next = found.location + found.length
            if next >= str.length { break }
            searchRange = NSRange(location: next, length: str.length - next)
        }
        return out
    }
}

enum WindowTheme {
    static let background = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .aqua
            ? NSColor(srgbRed: 0xec / 255.0, green: 0xe3 / 255.0, blue: 0xd0 / 255.0, alpha: 1.0)
            : NSColor(srgbRed: 0x13 / 255.0, green: 0x13 / 255.0, blue: 0x16 / 255.0, alpha: 1.0)
    }
}

extension NSWindow {
    @MainActor func applyAppBackground() {
        backgroundColor = WindowTheme.background
    }

    @MainActor func presentSocle(silent: Bool = false) {
        if !silent {
            NSApp.activate(ignoringOtherApps: true)
            makeKeyAndOrderFront(nil)
        } else {
            orderFront(nil)
        }
    }
}
