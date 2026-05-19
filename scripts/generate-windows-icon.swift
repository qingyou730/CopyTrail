#!/usr/bin/env swift

import Foundation

let rootURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let sourceDir = rootURL.appendingPathComponent("Resources/AppIcon.iconset", isDirectory: true)
let outputURL = rootURL.appendingPathComponent("windows/CopyTrail.Windows/Assets/AppIcon.ico")

let images: [(width: Int, height: Int, path: String)] = [
    (16, 16, "icon_16x16.png"),
    (32, 32, "icon_32x32.png"),
    (64, 64, "icon_32x32@2x.png"),
    (128, 128, "icon_128x128.png"),
    (256, 256, "icon_256x256.png")
]

func appendUInt16LE(_ value: Int, to data: inout Data) {
    data.append(UInt8(value & 0xff))
    data.append(UInt8((value >> 8) & 0xff))
}

func appendUInt32LE(_ value: Int, to data: inout Data) {
    data.append(UInt8(value & 0xff))
    data.append(UInt8((value >> 8) & 0xff))
    data.append(UInt8((value >> 16) & 0xff))
    data.append(UInt8((value >> 24) & 0xff))
}

let pngs = try images.map { image in
    (image.width, image.height, try Data(contentsOf: sourceDir.appendingPathComponent(image.path)))
}

var ico = Data()
appendUInt16LE(0, to: &ico)
appendUInt16LE(1, to: &ico)
appendUInt16LE(pngs.count, to: &ico)

var imageOffset = 6 + (16 * pngs.count)
for png in pngs {
    ico.append(UInt8(png.0 >= 256 ? 0 : png.0))
    ico.append(UInt8(png.1 >= 256 ? 0 : png.1))
    ico.append(0)
    ico.append(0)
    appendUInt16LE(1, to: &ico)
    appendUInt16LE(32, to: &ico)
    appendUInt32LE(png.2.count, to: &ico)
    appendUInt32LE(imageOffset, to: &ico)
    imageOffset += png.2.count
}

for png in pngs {
    ico.append(png.2)
}

try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try ico.write(to: outputURL, options: [.atomic])
print("Generated \(outputURL.path)")
