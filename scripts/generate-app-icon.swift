#!/usr/bin/env swift

import AppKit
import Foundation

let rootURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let resourcesURL = rootURL.appendingPathComponent("Resources", isDirectory: true)
let iconsetURL = resourcesURL.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let icnsURL = resourcesURL.appendingPathComponent("AppIcon.icns", isDirectory: false)
let previewURL = resourcesURL.appendingPathComponent("AppIcon.png", isDirectory: false)

try FileManager.default.createDirectory(at: resourcesURL, withIntermediateDirectories: true)
if FileManager.default.fileExists(atPath: iconsetURL.path) {
    try FileManager.default.removeItem(at: iconsetURL)
}
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
}

func drawShadow(_ blur: CGFloat, offset: CGSize, color: NSColor, _ draw: () -> Void) {
    let shadow = NSShadow()
    shadow.shadowBlurRadius = blur
    shadow.shadowOffset = offset
    shadow.shadowColor = color
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

func makeIcon(pixelSize: Int) -> NSImage {
    let size = CGFloat(pixelSize)
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let image = NSImage(size: rect.size)

    image.lockFocus()
    NSColor.clear.setFill()
    rect.fill()

    let inset = size * 0.045
    let backgroundRect = rect.insetBy(dx: inset, dy: inset)
    let background = NSBezierPath(
        roundedRect: backgroundRect,
        xRadius: size * 0.215,
        yRadius: size * 0.215
    )
    NSGradient(colors: [
        color(18, 31, 62),
        color(37, 111, 154),
        color(26, 181, 151)
    ])?.draw(in: background, angle: -38)

    color(255, 255, 255, 0.11).setFill()
    NSBezierPath(
        roundedRect: NSRect(x: size * 0.10, y: size * 0.56, width: size * 0.80, height: size * 0.28),
        xRadius: size * 0.11,
        yRadius: size * 0.11
    ).fill()

    drawShadow(size * 0.035, offset: CGSize(width: 0, height: -size * 0.018), color: color(0, 0, 0, 0.28)) {
        let boardRect = NSRect(x: size * 0.255, y: size * 0.205, width: size * 0.49, height: size * 0.58)
        let board = NSBezierPath(roundedRect: boardRect, xRadius: size * 0.052, yRadius: size * 0.052)
        color(248, 252, 255).setFill()
        board.fill()

        color(86, 111, 142, 0.22).setStroke()
        board.lineWidth = max(1, size * 0.007)
        board.stroke()
    }

    let clipRect = NSRect(x: size * 0.378, y: size * 0.735, width: size * 0.245, height: size * 0.09)
    let clip = NSBezierPath(roundedRect: clipRect, xRadius: size * 0.035, yRadius: size * 0.035)
    color(218, 230, 241).setFill()
    clip.fill()

    let lineColor = color(75, 102, 132, 0.42)
    lineColor.setStroke()
    for index in 0..<3 {
        let y = size * (0.615 - CGFloat(index) * 0.095)
        let line = NSBezierPath()
        line.move(to: NSPoint(x: size * 0.335, y: y))
        line.line(to: NSPoint(x: size * 0.635, y: y))
        line.lineWidth = max(2, size * 0.017)
        line.lineCapStyle = .round
        line.stroke()
    }

    drawShadow(size * 0.024, offset: CGSize(width: 0, height: -size * 0.012), color: color(0, 0, 0, 0.22)) {
        let tag = NSBezierPath()
        tag.move(to: NSPoint(x: size * 0.515, y: size * 0.285))
        tag.line(to: NSPoint(x: size * 0.812, y: size * 0.285))
        tag.curve(
            to: NSPoint(x: size * 0.858, y: size * 0.331),
            controlPoint1: NSPoint(x: size * 0.84, y: size * 0.285),
            controlPoint2: NSPoint(x: size * 0.858, y: size * 0.303)
        )
        tag.line(to: NSPoint(x: size * 0.858, y: size * 0.488))
        tag.curve(
            to: NSPoint(x: size * 0.812, y: size * 0.535),
            controlPoint1: NSPoint(x: size * 0.858, y: size * 0.516),
            controlPoint2: NSPoint(x: size * 0.84, y: size * 0.535)
        )
        tag.line(to: NSPoint(x: size * 0.578, y: size * 0.535))
        tag.line(to: NSPoint(x: size * 0.438, y: size * 0.41))
        tag.close()
        color(136, 235, 156).setFill()
        tag.fill()
        color(19, 82, 72, 0.20).setStroke()
        tag.lineWidth = max(1, size * 0.008)
        tag.stroke()

        color(21, 98, 91).setFill()
        NSBezierPath(
            ovalIn: NSRect(x: size * 0.552, y: size * 0.41, width: size * 0.052, height: size * 0.052)
        ).fill()
    }

    image.unlockFocus()
    return image
}

func writePNG(size: Int, name: String) throws {
    let image = makeIcon(pixelSize: size)
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let png = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "CopyTrailIcon", code: 1)
    }
    try png.write(to: iconsetURL.appendingPathComponent(name))
    if size == 1024 {
        try png.write(to: previewURL)
    }
}

let variants: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for variant in variants {
    try writePNG(size: variant.0, name: variant.1)
}

func appendBigEndianUInt32(_ value: Int, to data: inout Data) {
    let bytes = [
        UInt8((value >> 24) & 0xff),
        UInt8((value >> 16) & 0xff),
        UInt8((value >> 8) & 0xff),
        UInt8(value & 0xff)
    ]
    data.append(contentsOf: bytes)
}

func appendICNSChunk(type: String, pngName: String, to data: inout Data) throws {
    let png = try Data(contentsOf: iconsetURL.appendingPathComponent(pngName))
    data.append(type.data(using: .ascii)!)
    appendBigEndianUInt32(png.count + 8, to: &data)
    data.append(png)
}

let chunks: [(String, String)] = [
    ("icp4", "icon_16x16.png"),
    ("icp5", "icon_32x32.png"),
    ("icp6", "icon_32x32@2x.png"),
    ("ic07", "icon_128x128.png"),
    ("ic08", "icon_256x256.png"),
    ("ic09", "icon_512x512.png"),
    ("ic10", "icon_512x512@2x.png")
]

var body = Data()
for chunk in chunks {
    try appendICNSChunk(type: chunk.0, pngName: chunk.1, to: &body)
}

var icns = Data("icns".utf8)
appendBigEndianUInt32(body.count + 8, to: &icns)
icns.append(body)
try icns.write(to: icnsURL, options: [.atomic])

print("Generated \(icnsURL.path)")
