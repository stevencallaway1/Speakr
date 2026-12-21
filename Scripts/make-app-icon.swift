// Draws the Speakr app icon (white bars on a violet rounded square) into an
// .iconset folder, so the repository carries no binary image files.
// Scripts/build-app.sh runs this and packs the result with iconutil.
//
// Usage: swift Scripts/make-app-icon.swift <output.iconset>
//
// Geometry is on a 1024 canvas with the origin at the top left, matching
// design/speakr-app-icon.svg (an 824 square, 100 margin, 185.4 radius) and,
// at 16 px, design/speakr-app-icon-16.svg. Extension/scripts/icons.mjs draws
// the same icon for Chrome: keep the three in step.
import AppKit
import CoreGraphics
import Foundation

struct IconError: Error, CustomStringConvertible {
    let description: String
}

struct IconGeometry {
    let tile: CGRect
    let tileRadius: CGFloat
    let bars: [CGRect]

    static let large = IconGeometry(
        tile: CGRect(x: 100, y: 100, width: 824, height: 824),
        tileRadius: 185.4,
        bars: [
            CGRect(x: 312.2, y: 442.0, width: 53.6, height: 140.0),
            CGRect(x: 398.7, y: 384.3, width: 53.6, height: 255.4),
            CGRect(x: 485.2, y: 326.6, width: 53.6, height: 370.8),
            CGRect(x: 571.7, y: 384.3, width: 53.6, height: 255.4),
            CGRect(x: 658.2, y: 442.0, width: 53.6, height: 140.0),
        ]
    )

    // At 16 px five bars blur into one shape, so that size draws three 2 px
    // bars on whole pixels (64 units = 1 px).
    static let small = IconGeometry(
        tile: CGRect(x: 64, y: 64, width: 896, height: 896),
        tileRadius: 192,
        bars: [
            CGRect(x: 256, y: 320, width: 128, height: 384),
            CGRect(x: 448, y: 192, width: 128, height: 640),
            CGRect(x: 640, y: 320, width: 128, height: 384),
        ]
    )
}

func srgb(_ hex: UInt32) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: 1
    )
}

func pill(_ rect: CGRect) -> CGPath {
    // Slightly under half the short side, so the path never trips the
    // corner-size precondition on a rounding error.
    let radius = min(rect.width, rect.height) / 2 - 0.001
    return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func renderIcon(pixels: Int) throws -> Data {
    let geometry = pixels <= 16 ? IconGeometry.small : IconGeometry.large
    guard let space = CGColorSpace(name: CGColorSpace.sRGB) else {
        throw IconError(description: "sRGB color space unavailable")
    }
    guard let ctx = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw IconError(description: "could not create a \(pixels) px bitmap")
    }
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // Work in 1024 units with the origin at the top left.
    let scale = CGFloat(pixels) / 1024
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: scale, y: -scale)

    // Tile with the violet gradient (iconFill).
    guard let gradient = CGGradient(
        colorsSpace: space,
        colors: [srgb(0x8474FF), srgb(0x5142D2)] as CFArray,
        locations: [0, 1]
    ) else {
        throw IconError(description: "could not create the gradient")
    }
    ctx.saveGState()
    ctx.addPath(CGPath(
        roundedRect: geometry.tile,
        cornerWidth: geometry.tileRadius,
        cornerHeight: geometry.tileRadius,
        transform: nil
    ))
    ctx.clip()
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: 371, y: 125),
        end: CGPoint(x: 653, y: 899),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    ctx.restoreGState()

    // The mark, centered.
    ctx.setFillColor(srgb(0xFFFFFF))
    for bar in geometry.bars {
        ctx.addPath(pill(bar))
    }
    ctx.fillPath()

    guard let image = ctx.makeImage() else {
        throw IconError(description: "could not read back the \(pixels) px bitmap")
    }
    let rep = NSBitmapImageRep(cgImage: image)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        throw IconError(description: "could not encode the \(pixels) px PNG")
    }
    return png
}

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: swift Scripts/make-app-icon.swift <output.iconset>\n".utf8))
    exit(2)
}

// The names iconutil expects, with the pixel size of each.
let entries: [(name: String, pixels: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

do {
    let outDir = URL(fileURLWithPath: arguments[1], isDirectory: true)
    try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
    for entry in entries {
        let png = try renderIcon(pixels: entry.pixels)
        try png.write(to: outDir.appendingPathComponent(entry.name))
    }
} catch {
    FileHandle.standardError.write(Data("make-app-icon: \(error)\n".utf8))
    exit(1)
}
