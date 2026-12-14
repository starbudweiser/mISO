#!/usr/bin/env swift
import AppKit
import Foundation

/// Génère l'icône plate mISO (1024x1024, squircle 824 px, fond cyan uni, motif disque optique blanc #FFFFFF,
/// sans ombre ni bordure ni effet de verre) puis construit assets/AppIcon.icns via iconutil.
let fm = FileManager.default
let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
let assetsDir = cwd.appendingPathComponent("assets", isDirectory: true)
try fm.createDirectory(at: assetsDir, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int, pointSize: Int? = nil) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    let pt = pointSize ?? pixelSize
    rep.size = NSSize(width: pt, height: pt)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { fatalError("CGContext indisponible") }

    let s = CGFloat(pt)
    let scale = s / 1024.0
    ctx.clear(CGRect(x: 0, y: 0, width: s, height: s))

    // Squircle plat 824 x 824 centré dans 1024 x 1024 (marge 100 px, rayon 186 px)
    let inset = 100.0 * scale
    let side = 824.0 * scale
    let corner = 186.0 * scale
    let rect = CGRect(x: inset, y: inset, width: side, height: side)
    let bgPath = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    // Dégradé cyan plat sobre (sans ombre ni bordure)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()
    let cs = CGColorSpaceCreateDeviceRGB()
    let colors = [
        CGColor(colorSpace: cs, components: [0x0c / 255.0, 0x67 / 255.0, 0x82 / 255.0, 1.0])!,
        CGColor(colorSpace: cs, components: [0x08 / 255.0, 0x91 / 255.0, 0xb2 / 255.0, 1.0])!
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: rect.minX, y: rect.minY),
            end: CGPoint(x: rect.maxX, y: rect.maxY),
            options: []
        )
    }
    ctx.restoreGState()

    // Motif disque optique blanc pur (#FFFFFF) — compatible mode icônes sombres macOS
    let center = CGPoint(x: s * 0.5, y: s * 0.5)
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 1])!)
    ctx.setFillColor(CGColor(colorSpace: cs, components: [1, 1, 1, 1])!)

    // Anneau extérieur du disque
    let outerR = 256.0 * scale
    ctx.setLineWidth(52.0 * scale)
    ctx.addArc(center: center, radius: outerR, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    // Moyeu central
    let innerR = 78.0 * scale
    ctx.setLineWidth(38.0 * scale)
    ctx.addArc(center: center, radius: innerR, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    // Deux arcs de reflet optique nets (haut-droit et bas-gauche)
    ctx.setLineWidth(30.0 * scale)
    ctx.setLineCap(.round)
    ctx.addArc(center: center, radius: 168.0 * scale, startAngle: .pi * 0.12, endAngle: .pi * 0.44, clockwise: false)
    ctx.strokePath()
    ctx.addArc(center: center, radius: 168.0 * scale, startAngle: .pi * 1.12, endAngle: .pi * 1.44, clockwise: false)
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func savePNG(_ rep: NSBitmapImageRep, to url: URL) throws {
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "gen_icon", code: 1)
    }
    try data.write(to: url)
}

// 1024px maître
let master = renderIcon(pixelSize: 1024)
try savePNG(master, to: assetsDir.appendingPathComponent("AppIcon-1024.png"))

// Construction directe du fichier .icns standard Apple (blocs PNG embarqués : 16..1024 px)
let icnsEntries: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("icp6", 64),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

var chunks = Data()
for (fourCC, px) in icnsEntries {
    let rep = renderIcon(pixelSize: px, pointSize: px)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("Échec PNG \(px)")
    }
    var block = Data(fourCC.utf8)
    var len = UInt32(8 + png.count).bigEndian
    block.append(Data(bytes: &len, count: 4))
    block.append(png)
    chunks.append(block)
}

var icns = Data("icns".utf8)
var totalLen = UInt32(8 + chunks.count).bigEndian
icns.append(Data(bytes: &totalLen, count: 4))
icns.append(chunks)

let icnsURL = assetsDir.appendingPathComponent("AppIcon.icns")
try icns.write(to: icnsURL)
try? fm.removeItem(at: assetsDir.appendingPathComponent("AppIcon.iconset"))
print("OK : assets/AppIcon.icns (\(icns.count) octets) et assets/AppIcon-1024.png générés")
