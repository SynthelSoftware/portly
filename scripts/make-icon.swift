// Builds the Portly .iconset from the square logo, clipped to the macOS app icon shape.
//
// Usage: swift scripts/make-icon.swift logo/Portly-logo.png <out.iconset>
//        iconutil -c icns <out.iconset> -o Sources/Portly/Resources/AppIcon.icns

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let canvas: CGFloat = 1024
// Apple's macOS icon grid: an 824-point rounded square centred on the 1024 canvas, transparent outside.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let cornerRadius: CGFloat = 185

func loadImage(_ url: URL) throws -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { throw CocoaError(.fileReadCorruptFile) }
    return image
}

func writePNG(_ logo: CGImage, pixels: Int, to url: URL) throws {
    guard
        let ctx = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(pixels) / canvas, y: CGFloat(pixels) / canvas)
    ctx.addPath(CGPath(roundedRect: tile, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil))
    ctx.clip()
    ctx.draw(logo, in: tile)
    guard let image = ctx.makeImage(),
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
}

guard CommandLine.arguments.count == 3 else {
    FileHandle.standardError.write("usage: swift make-icon.swift <logo.png> <out.iconset>\n".data(using: .utf8)!)
    exit(64)
}

let logo = try loadImage(URL(fileURLWithPath: CommandLine.arguments[1]))
let out = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try writePNG(logo, pixels: points, to: out.appendingPathComponent("icon_\(points)x\(points).png"))
    try writePNG(logo, pixels: points * 2, to: out.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
