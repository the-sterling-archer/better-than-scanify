// Draws the app icon (a scanned page on a blue tile) into AppIcon.iconset.
// Run by build.sh; iconutil turns the set into AppIcon.icns.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func draw(_ px: Int) -> CGImage {
    let s = CGFloat(px)
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Tile: macOS icon grid, 824/1024 body with rounded corners.
    let inset = s * 100 / 1024
    let tile = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: s * 0.18, cornerHeight: s * 0.18, transform: nil)
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                          colors: [CGColor(red: 0.16, green: 0.42, blue: 0.86, alpha: 1),
                                   CGColor(red: 0.08, green: 0.22, blue: 0.55, alpha: 1)] as CFArray,
                          locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s), end: CGPoint(x: 0, y: 0), options: [])
    ctx.restoreGState()

    // Page with a folded corner.
    let pw = s * 0.44, ph = pw * 1.414
    let page = CGRect(x: (s - pw) / 2, y: (s - ph) / 2, width: pw, height: ph)
    let fold = pw * 0.22
    let pagePath = CGMutablePath()
    pagePath.move(to: CGPoint(x: page.minX, y: page.minY))
    pagePath.addLine(to: CGPoint(x: page.maxX, y: page.minY))
    pagePath.addLine(to: CGPoint(x: page.maxX, y: page.maxY - fold))
    pagePath.addLine(to: CGPoint(x: page.maxX - fold, y: page.maxY))
    pagePath.addLine(to: CGPoint(x: page.minX, y: page.maxY))
    pagePath.closeSubpath()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03,
                  color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.35))
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.addPath(pagePath)
    ctx.fillPath()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    ctx.setFillColor(CGColor(red: 0.82, green: 0.86, blue: 0.92, alpha: 1))
    ctx.move(to: CGPoint(x: page.maxX - fold, y: page.maxY))
    ctx.addLine(to: CGPoint(x: page.maxX - fold, y: page.maxY - fold))
    ctx.addLine(to: CGPoint(x: page.maxX, y: page.maxY - fold))
    ctx.closePath()
    ctx.fillPath()

    // Text lines.
    ctx.setFillColor(CGColor(red: 0.62, green: 0.66, blue: 0.72, alpha: 1))
    let lineH = ph * 0.035
    for n in 0..<9 {
        let y = page.maxY - ph * 0.22 - CGFloat(n) * ph * 0.075
        let w = (n % 3 == 2 ? 0.5 : 0.72) * pw
        ctx.fill(CGRect(x: page.minX + pw * 0.14, y: y, width: w, height: lineH))
    }

    // Scan beam across the page.
    ctx.setFillColor(CGColor(red: 0.30, green: 0.85, blue: 0.55, alpha: 0.95))
    ctx.fill(CGRect(x: page.minX - pw * 0.08, y: page.midY - s * 0.012, width: pw * 1.16, height: s * 0.024))
    return ctx.makeImage()!
}

let sizes: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, px) in sizes {
    let url = URL(fileURLWithPath: "\(outDir)/\(name).png")
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, draw(px), nil)
    CGImageDestinationFinalize(dest)
}
print("icons written to \(outDir)")
