import AppKit
import CoreText

// Renders the "Algo Interview Workout" icon: code braces as the plates of a dumbbell.
// Usage: swift render.swift <outdir> [style] where style = apple | windows
// apple:   full-bleed opaque square (the OS rounds it).
// windows: rounded square with transparent corners.

let args = CommandLine.arguments
let outDir = args.count > 1 ? args[1] : "."
let style = args.count > 2 ? args[2] : "apple"

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r/255, g/255, b/255, a])!
}

let indigoTop = rgb(97, 92, 232)
let indigoBottom = rgb(60, 50, 168)
let white = rgb(255, 255, 255)
let yellow = rgb(255, 209, 61)
let yellowDark = rgb(236, 180, 20)

func draw(size px: Int, style: String) -> CGImage {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: cs, bitmapInfo: (style == "apple" ? CGImageAlphaInfo.noneSkipLast : CGImageAlphaInfo.premultipliedLast).rawValue)!
    let s = CGFloat(px) / 1024.0           // design units are 1024
    let rect = CGRect(x: 0, y: 0, width: px, height: px)
    ctx.saveGState()
    if style == "windows" {
        let radius = CGFloat(px) * 0.2
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.clip()
    }
    // Background gradient
    let grad = CGGradient(colorsSpace: cs, colors: [indigoTop, indigoBottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: CGFloat(px)), end: CGPoint(x: CGFloat(px) * 0.4, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

    ctx.scaleBy(x: s, y: s)                 // now draw in 1024-unit space, origin bottom-left
    let small = px <= 32
    let tiny = px <= 20

    // --- Dumbbell geometry (1024 space, y up, centre 512,512) ---
    let cy: CGFloat = 512
    // Plates: outer small, inner large (classic dumbbell silhouette)
    let barH: CGFloat = small ? 150 : 76
    let barHalf: CGFloat = small ? 330 : 150      // half length of the bar
    let innerW: CGFloat = small ? 150 : 74
    let innerH: CGFloat = small ? 560 : 320
    let outerW: CGFloat = small ? 0 : 46
    let outerH: CGFloat = 210
    let r: CGFloat = small ? 50 : 22

    func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ rad: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: rad, cornerHeight: rad, transform: nil)
    }

    // Shadow under the dumbbell for depth (skip when tiny)
    if !tiny {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: rgb(0, 0, 0, 0.28))
        ctx.setFillColor(yellow)
        ctx.addPath(rr(512 - barHalf, cy - barH/2, barHalf * 2, barH, barH/2))
        ctx.fillPath()
        ctx.restoreGState()
    }

    // Bar
    ctx.setFillColor(yellow)
    ctx.addPath(rr(512 - barHalf, cy - barH/2, barHalf * 2, barH, barH/2))
    ctx.fillPath()
    // Inner plates
    for sign: CGFloat in [-1, 1] {
        let x = sign < 0 ? (512 - barHalf - innerW + 20) : (512 + barHalf - 20)
        ctx.setFillColor(yellow)
        ctx.addPath(rr(x, cy - innerH/2, innerW, innerH, r))
        ctx.fillPath()
        // Outer plates
        if outerW > 0 {
            let ox = sign < 0 ? (x - outerW + 14) : (x + innerW - 14)
            ctx.setFillColor(yellow)
            ctx.addPath(rr(ox, cy - outerH/2, outerW, outerH, r))
            ctx.fillPath()
        }
    }

    // --- Braces: white "{" "}" framing the dumbbell ---
    if !small {
        let font = CTFontCreateWithName("Menlo-Bold" as CFString, 430, nil)
        func drawGlyph(_ str: String, centreX: CGFloat) {
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: str, attributes: attrs))
            let bounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: rgb(0, 0, 0, 0.22))
            ctx.textPosition = CGPoint(x: centreX - bounds.midX, y: cy - bounds.midY)
            CTLineDraw(line, ctx)
            ctx.restoreGState()
        }
        drawGlyph("{", centreX: 168)
        drawGlyph("}", centreX: 856)
    }
    ctx.restoreGState()
    return ctx.makeImage()!
}

func writePNG(_ img: CGImage, _ path: String) {
    let rep = NSBitmapImageRep(cgImage: img)
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: path))
}

let sizes: [Int] = style == "apple" ? [1024, 512, 256, 128, 64, 32, 16] : [256, 64, 48, 40, 32, 24, 20, 16]
for sz in sizes {
    writePNG(draw(size: sz, style: style), "\(outDir)/\(style)-\(sz).png")
}
print("ok")
