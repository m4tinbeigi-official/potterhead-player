import AppKit
import CoreGraphics
import Foundation

func renderIcon(size: Int, outputURL: URL) {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Could not create CGContext")
    }

    // Background rounded square (macOS squircle proportion)
    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = s * 0.205
    let outerPath = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.015), blur: s * 0.04, color: NSColor.black.withAlphaComponent(0.55).cgColor)
    ctx.addPath(outerPath)
    ctx.setFillColor(NSColor(srgbRed: 0.043, green: 0.047, blue: 0.063, alpha: 1).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip inside rounded square
    ctx.saveGState()
    ctx.addPath(outerPath)
    ctx.clip()

    // Rich obsidian radial gradient with warm candlelit glow behind play emblem
    let bgColors = [
        NSColor(srgbRed: 0.145, green: 0.125, blue: 0.085, alpha: 1).cgColor,
        NSColor(srgbRed: 0.075, green: 0.082, blue: 0.118, alpha: 1).cgColor,
        NSColor(srgbRed: 0.035, green: 0.039, blue: 0.055, alpha: 1).cgColor,
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawRadialGradient(
            grad,
            startCenter: CGPoint(x: s * 0.52, y: s * 0.53),
            startRadius: 0,
            endCenter: CGPoint(x: s * 0.5, y: s * 0.5),
            endRadius: s * 0.58,
            options: [.drawsAfterEndLocation]
        )
    }

    // Subtle concentric arcane halo rings
    let haloCenter = CGPoint(x: s * 0.5, y: s * 0.5)
    ctx.setStrokeColor(NSColor(srgbRed: 0.831, green: 0.659, blue: 0.294, alpha: 0.18).cgColor)
    ctx.setLineWidth(max(1, s * 0.004))
    ctx.addEllipse(in: CGRect(x: haloCenter.x - s * 0.285, y: haloCenter.y - s * 0.285, width: s * 0.57, height: s * 0.57))
    ctx.strokePath()

    ctx.setStrokeColor(NSColor(srgbRed: 0.831, green: 0.659, blue: 0.294, alpha: 0.10).cgColor)
    ctx.addEllipse(in: CGRect(x: haloCenter.x - s * 0.335, y: haloCenter.y - s * 0.335, width: s * 0.67, height: s * 0.67))
    ctx.strokePath()

    // Inner gold frame border
    let frameInset = s * 0.118
    let frameRect = CGRect(x: frameInset, y: frameInset, width: s - frameInset * 2, height: s - frameInset * 2)
    let framePath = CGPath(roundedRect: frameRect, cornerWidth: s * 0.165, cornerHeight: s * 0.165, transform: nil)
    ctx.addPath(framePath)
    ctx.setStrokeColor(NSColor(srgbRed: 0.831, green: 0.659, blue: 0.294, alpha: 0.55).cgColor)
    ctx.setLineWidth(max(1.5, s * 0.011))
    ctx.strokePath()

    // Play triangle (cinema + magical gold metallic gradient)
    let triPath = CGMutablePath()
    let leftX = s * 0.395
    let rightX = s * 0.685
    let midY = s * 0.50
    let halfH = s * 0.195
    triPath.move(to: CGPoint(x: leftX, y: midY + halfH))
    triPath.addLine(to: CGPoint(x: rightX, y: midY))
    triPath.addLine(to: CGPoint(x: leftX, y: midY - halfH))
    triPath.closeSubpath()

    // Rounded feel via thick stroke join + fill with linear gold gradient
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.008), blur: s * 0.035, color: NSColor(srgbRed: 0.89, green: 0.72, blue: 0.33, alpha: 0.45).cgColor)
    ctx.addPath(triPath)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(s * 0.032)
    ctx.setStrokeColor(NSColor(srgbRed: 0.831, green: 0.659, blue: 0.294, alpha: 1).cgColor)
    ctx.strokePath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(triPath)
    ctx.clip()
    let goldColors = [
        NSColor(srgbRed: 0.965, green: 0.847, blue: 0.545, alpha: 1).cgColor,
        NSColor(srgbRed: 0.831, green: 0.659, blue: 0.294, alpha: 1).cgColor,
        NSColor(srgbRed: 0.635, green: 0.467, blue: 0.165, alpha: 1).cgColor,
    ] as CFArray
    if let goldGrad = CGGradient(colorsSpace: colorSpace, colors: goldColors, locations: [0.0, 0.5, 1.0]) {
        ctx.drawLinearGradient(
            goldGrad,
            start: CGPoint(x: leftX, y: midY + halfH),
            end: CGPoint(x: rightX, y: midY - halfH),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }
    ctx.restoreGState()

    // Subtle dark inner circle cutout + vertical wand line inside the play triangle (homage to wizardry & cinema)
    if size >= 64 {
        let lineCenterX = s * 0.485
        ctx.setStrokeColor(NSColor(srgbRed: 0.05, green: 0.055, blue: 0.075, alpha: 0.78).cgColor)
        ctx.setLineWidth(max(1.5, s * 0.013))
        ctx.move(to: CGPoint(x: lineCenterX, y: midY - s * 0.115))
        ctx.addLine(to: CGPoint(x: lineCenterX, y: midY + s * 0.115))
        ctx.strokePath()

        let innerR = s * 0.068
        ctx.addEllipse(in: CGRect(x: lineCenterX - innerR, y: midY - innerR, width: innerR * 2, height: innerR * 2))
        ctx.strokePath()
    }

    // Small four-point golden spark at upper-right corner of the play icon
    let sx = s * 0.715
    let sy = s * 0.715
    let sr = s * 0.048
    let spark = CGMutablePath()
    spark.move(to: CGPoint(x: sx, y: sy + sr))
    spark.addQuadCurve(to: CGPoint(x: sx + sr, y: sy), control: CGPoint(x: sx + sr * 0.18, y: sy + sr * 0.18))
    spark.addQuadCurve(to: CGPoint(x: sx, y: sy - sr), control: CGPoint(x: sx + sr * 0.18, y: sy - sr * 0.18))
    spark.addQuadCurve(to: CGPoint(x: sx - sr, y: sy), control: CGPoint(x: sx - sr * 0.18, y: sy - sr * 0.18))
    spark.addQuadCurve(to: CGPoint(x: sx, y: sy + sr), control: CGPoint(x: sx - sr * 0.18, y: sy + sr * 0.18))
    spark.closeSubpath()
    ctx.setFillColor(NSColor(srgbRed: 0.985, green: 0.918, blue: 0.72, alpha: 0.95).cgColor)
    ctx.addPath(spark)
    ctx.fillPath()

    ctx.restoreGState()

    // Outer subtle rim highlight
    ctx.addPath(outerPath)
    ctx.setStrokeColor(NSColor(srgbRed: 0.90, green: 0.76, blue: 0.44, alpha: 0.35).cgColor)
    ctx.setLineWidth(max(1, s * 0.006))
    ctx.strokePath()

    guard let image = ctx.makeImage() else {
        fatalError("Could not build CGImage")
    }
    let rep = NSBitmapImageRep(cgImage: image)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("Could not encode PNG")
    }
    try! png.write(to: outputURL)
}

let args = CommandLine.arguments
let outDir = args.count > 1 ? args[1] : "build/AppIcon.iconset"
let fm = FileManager.default
try? fm.removeItem(atPath: outDir)
try! fm.createDirectory(atPath: outDir, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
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

for (name, px) in specs {
    renderIcon(size: px, outputURL: URL(fileURLWithPath: "\(outDir)/\(name)"))
}
print("Generated iconset at \(outDir)")
