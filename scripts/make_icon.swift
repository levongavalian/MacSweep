// Turns art/icon-artwork.png into a macOS .iconset: cropped, rounded, with the standard margin and shadow.
// Usage: swift make_icon.swift <artwork.png> <output.iconset>
import AppKit

let args = CommandLine.arguments
let out = URL(fileURLWithPath: args[2])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

guard let art = NSBitmapImageRep(data: try Data(contentsOf: URL(fileURLWithPath: args[1])))?.cgImage else {
    fatalError("Can't read \(args[1])")
}
// Crop close to the planet, a little closer for small sizes. y counts from the top of the artwork.
let center = CGPoint(x: 0.505, y: 0.495)

func render(_ px: Int) -> Data {
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    let k = Double(px) / 1024
    ctx.scaleBy(x: k, y: k)

    let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tile = CGPath(roundedRect: rect, cornerWidth: 186, cornerHeight: 186, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12 * k), blur: 28 * k, color: CGColor(gray: 0, alpha: 0.35))
    ctx.addPath(tile); ctx.setFillColor(CGColor(red: 0.6, green: 0.84, blue: 0.75, alpha: 1)); ctx.fillPath()
    ctx.restoreGState()

    let w = Double(art.width), side = w * (px <= 64 ? 0.80 : 0.86)
    let crop = CGRect(x: center.x * w - side / 2, y: center.y * w - side / 2, width: side, height: side)
        .intersection(CGRect(x: 0, y: 0, width: art.width, height: art.height))
    ctx.addPath(tile); ctx.clip()
    ctx.draw(art.cropping(to: crop)!, in: rect)
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: out.appending(path: "icon_\(base)x\(base).png"))
    try render(base * 2).write(to: out.appending(path: "icon_\(base)x\(base)@2x.png"))
}
print("icon written to \(out.path)")
