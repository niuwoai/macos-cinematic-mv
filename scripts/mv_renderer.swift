import Foundation
import AVFoundation
import CoreImage
import CoreGraphics
import CoreText
import AppKit
import Metal

// MARK: - Data Models
struct ShotConfig: Codable {
    let id: String
    let photo: String
    let start: Double
    let end: Double
    let style: String       // "parallax" | "cinema" | "filmcard"
    let grade: String       // "warm_nostalgia" | "golden_radiant" | "film_memory" | "tender_mood" | "sunset_finale"
    let trans: String       // "crossfade" | "lightleak" | "blurfade" | "zoomfade"
    let trans_dur: Double
    let z0: Double
    let z1: Double
    let px0: Double
    let py0: Double
    let px1: Double
    let py1: Double
    let parallax: Double
    let bg_blur: Double
    let card_label: String?
    let card_tilt0: Double?
    let card_tilt1: Double?
    let focal_x_override: Double?
    let focal_y_override: Double?
}

struct PhotoAssetConfig: Codable {
    let path: String
    let mask_path: String
    let focal_x: Double
    let focal_y: Double
}

struct LyricItem: Codable {
    let start: Double
    let end: Double
    let text: String
    let chorus: Bool?
}

struct TitleCardConfig: Codable {
    let start: Double
    let end: Double
    let title: String
    let subtitle: String
    let cy_ratio: Double?
}

struct ClosingCardConfig: Codable {
    let start: Double
    let end: Double
    let line1: String
    let line2: String
    let cy_ratio: Double?
}

struct TimelineConfig: Codable {
    let width: Int
    let height: Int
    let fps: Int
    let total_frames: Int
    let audio_features_path: String
    let output_video_path: String
    let photos: [String: PhotoAssetConfig]
    let shots: [ShotConfig]
    let lyrics: [LyricItem]
    let title_card: TitleCardConfig
    let closing_card: ClosingCardConfig
}

struct AudioFeatures: Codable {
    let rms: [Double]
    let bass: [Double]
    let mid: [Double]
}

// MARK: - Easing & Math
@inline(__always) func clamp(_ x: Double, _ a: Double, _ b: Double) -> Double {
    return min(b, max(a, x))
}
@inline(__always) func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
    return a + (b - a) * t
}
@inline(__always) func smoothstep(_ t: Double) -> Double {
    let u = clamp(t, 0, 1)
    return u * u * (3 - 2 * u)
}
@inline(__always) func easeInOutSine(_ t: Double) -> Double {
    let u = clamp(t, 0, 1)
    return 0.5 - 0.5 * cos(Double.pi * u)
}
@inline(__always) func easeOutCubic(_ t: Double) -> Double {
    let u = clamp(t, 0, 1)
    return 1.0 - pow(1.0 - u, 3.0)
}

// MARK: - Pre-loaded Photo Texture Cache
struct LoadedPhoto {
    let full: CIImage
    let mask: CIImage
    let fgCutout: CIImage
    let bgBlurredCache: [Int: CIImage]
    let width: Double
    let height: Double
    let focalX: Double
    let focalY: Double
}

// MARK: - CoreGraphics Texture Helpers
func createRGBAImage(width: Int, height: Int, draw: (CGContext) -> Void) -> CIImage {
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.setShouldSmoothFonts(true)
    draw(ctx)
    let cg = ctx.makeImage()!
    return CIImage(cgImage: cg)
}

func makeScrimGradient(width: Int, height: Int) -> CIImage {
    return createRGBAImage(width: width, height: height) { ctx in
        let cs = CGColorSpaceCreateDeviceRGB()
        let colors: [CGFloat] = [
            0.03, 0.025, 0.035, 0.72,
            0.03, 0.025, 0.035, 0.42,
            0.03, 0.025, 0.035, 0.14,
            0.03, 0.025, 0.035, 0.00
        ]
        let locs: [CGFloat] = [0.0, 0.16, 0.28, 0.38]
        if let grad = CGGradient(colorSpace: cs, colorComponents: colors, locations: locs, count: 4) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: 0, y: CGFloat(height)),
                options: [.drawsAfterEndLocation]
            )
        }
    }
}

func makeSoftOrb(size: Int, r: CGFloat, g: CGFloat, b: CGFloat) -> CIImage {
    return createRGBAImage(width: size, height: size) { ctx in
        let cs = CGColorSpaceCreateDeviceRGB()
        let colors: [CGFloat] = [
            r, g, b, 0.95,
            r, g, b, 0.45,
            r, g, b, 0.08,
            r, g, b, 0.00
        ]
        let locs: [CGFloat] = [0.0, 0.32, 0.72, 1.0]
        if let grad = CGGradient(colorSpace: cs, colorComponents: colors, locations: locs, count: 4) {
            let c = CGPoint(x: CGFloat(size) / 2, y: CGFloat(size) / 2)
            ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: CGFloat(size) / 2, options: [])
        }
    }
}

func makeLightLeakTexture(width: Int, height: Int) -> CIImage {
    return createRGBAImage(width: width, height: height) { ctx in
        let cs = CGColorSpaceCreateDeviceRGB()
        let c1 = CGPoint(x: CGFloat(width) * 0.22, y: CGFloat(height) * 0.76)
        let cols1: [CGFloat] = [
            1.0, 0.84, 0.56, 0.92,
            1.0, 0.62, 0.34, 0.48,
            0.95, 0.42, 0.24, 0.0
        ]
        if let g1 = CGGradient(colorSpace: cs, colorComponents: cols1, locations: [0.0, 0.45, 1.0], count: 3) {
            ctx.drawRadialGradient(g1, startCenter: c1, startRadius: 0, endCenter: c1, endRadius: CGFloat(width) * 0.95, options: [])
        }
        let c2 = CGPoint(x: CGFloat(width) * 0.85, y: CGFloat(height) * 0.32)
        let cols2: [CGFloat] = [
            1.0, 0.90, 0.70, 0.75,
            1.0, 0.68, 0.42, 0.32,
            1.0, 0.50, 0.25, 0.0
        ]
        if let g2 = CGGradient(colorSpace: cs, colorComponents: cols2, locations: [0.0, 0.5, 1.0], count: 3) {
            ctx.drawRadialGradient(g2, startCenter: c2, startRadius: 0, endCenter: c2, endRadius: CGFloat(width) * 0.85, options: [])
        }
    }
}

func makeFont(preferred: [String], size: CGFloat) -> NSFont {
    for name in preferred {
        if let f = NSFont(name: name, size: size) { return f }
    }
    return NSFont.systemFont(ofSize: size, weight: .light)
}

func drawCenteredText(ctx: CGContext, text: String, font: NSFont, color: NSColor, kern: CGFloat, centerX: CGFloat, baselineY: CGFloat, shadowBlur: CGFloat = 14, shadowAlpha: CGFloat = 0.75) {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .kern: kern
    ]
    let attrStr = NSAttributedString(string: text, attributes: attrs)
    let line = CTLineCreateWithAttributedString(attrStr)
    let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
    let x = centerX - bounds.width / 2.0 - bounds.origin.x

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: shadowBlur, color: NSColor(white: 0.0, alpha: shadowAlpha).cgColor)
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: x, y: baselineY)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

func renderLyricOverlay(text: String, isChorus: Bool, width: Int, height: Int) -> CIImage {
    let stripH = 220
    let img = createRGBAImage(width: width, height: stripH) { ctx in
        let fontSize: CGFloat = isChorus ? 44 : 40
        let font = makeFont(preferred: ["STSongti-SC-Regular", "Songti SC", "STSong", "PingFangSC-Light", "HiraginoSansGB-W3"], size: fontSize)
        let color = isChorus
            ? NSColor(calibratedRed: 1.0, green: 0.97, blue: 0.89, alpha: 0.98)
            : NSColor(calibratedRed: 0.98, green: 0.97, blue: 0.95, alpha: 0.94)
        let kern: CGFloat = isChorus ? 4.5 : 3.5

        if text.count > 15, let spaceIdx = text.firstIndex(of: " ") {
            let p1 = String(text[..<spaceIdx]).trimmingCharacters(in: .whitespaces)
            let p2 = String(text[text.index(after: spaceIdx)...]).trimmingCharacters(in: .whitespaces)
            drawCenteredText(ctx: ctx, text: p1, font: font, color: color, kern: kern, centerX: CGFloat(width)/2, baselineY: 126, shadowBlur: 16, shadowAlpha: 0.85)
            drawCenteredText(ctx: ctx, text: p2, font: font, color: color, kern: kern, centerX: CGFloat(width)/2, baselineY: 66, shadowBlur: 16, shadowAlpha: 0.85)
        } else {
            drawCenteredText(ctx: ctx, text: text, font: font, color: color, kern: kern, centerX: CGFloat(width)/2, baselineY: 96, shadowBlur: 16, shadowAlpha: 0.85)
        }

        if isChorus {
            ctx.saveGState()
            ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 0.84, blue: 0.55, alpha: 0.55).cgColor)
            let barW: CGFloat = 56
            ctx.fill(CGRect(x: CGFloat(width)/2 - barW/2, y: 34, width: barW, height: 1.8))
            ctx.restoreGState()
        }
    }
    return img.transformed(by: CGAffineTransform(translationX: 0, y: 255))
}

func renderTitleCard(title: String, subtitle: String, cyRatio: Double, width: Int, height: Int) -> CIImage {
    return createRGBAImage(width: width, height: height) { ctx in
        let titleFont = makeFont(preferred: ["STSongti-SC-Bold", "STSongti-SC-Regular", "Songti SC", "STSong"], size: 64)
        let subFont = makeFont(preferred: ["PingFangSC-Light", "STHeitiSC-Light", "HiraginoSansGB-W3"], size: 28)
        let ivory = NSColor(calibratedRed: 1.0, green: 0.98, blue: 0.93, alpha: 0.98)
        let gold = NSColor(calibratedRed: 0.98, green: 0.86, blue: 0.62, alpha: 0.90)

        let cy: CGFloat = CGFloat(height) * CGFloat(cyRatio)
        drawCenteredText(ctx: ctx, text: title, font: titleFont, color: ivory, kern: 8.0, centerX: CGFloat(width)/2, baselineY: cy, shadowBlur: 24, shadowAlpha: 0.82)

        ctx.saveGState()
        ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 0.85, blue: 0.58, alpha: 0.72).cgColor)
        ctx.fill(CGRect(x: CGFloat(width)/2 - 90, y: cy - 34, width: 180, height: 1.5))
        ctx.restoreGState()

        drawCenteredText(ctx: ctx, text: subtitle, font: subFont, color: gold, kern: 7.0, centerX: CGFloat(width)/2, baselineY: cy - 84, shadowBlur: 18, shadowAlpha: 0.8)
    }
}

func renderClosingCard(line1: String, line2: String, cyRatio: Double, width: Int, height: Int) -> CIImage {
    return createRGBAImage(width: width, height: height) { ctx in
        // Translucent warm-dark veil (never pure black—keeps hero background glowing!)
        ctx.setFillColor(NSColor(calibratedRed: 0.04, green: 0.03, blue: 0.05, alpha: 0.44).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let f1 = makeFont(preferred: ["STSongti-SC-Regular", "Songti SC", "STSong"], size: 50)
        let f2 = makeFont(preferred: ["PingFangSC-Light", "STHeitiSC-Light", "HiraginoSansGB-W3"], size: 28)
        let ivory = NSColor(calibratedRed: 1.0, green: 0.97, blue: 0.91, alpha: 0.98)
        let gold = NSColor(calibratedRed: 0.96, green: 0.84, blue: 0.60, alpha: 0.88)

        let cy: CGFloat = CGFloat(height) * CGFloat(cyRatio)
        drawCenteredText(ctx: ctx, text: line1, font: f1, color: ivory, kern: 6.5, centerX: CGFloat(width)/2, baselineY: cy, shadowBlur: 22, shadowAlpha: 0.8)

        ctx.saveGState()
        ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 0.85, blue: 0.58, alpha: 0.68).cgColor)
        ctx.fill(CGRect(x: CGFloat(width)/2 - 70, y: cy - 36, width: 140, height: 1.5))
        ctx.restoreGState()

        drawCenteredText(ctx: ctx, text: line2, font: f2, color: gold, kern: 5.5, centerX: CGFloat(width)/2, baselineY: cy - 86, shadowBlur: 16, shadowAlpha: 0.75)
    }
}

func makeFilmCardFrame(photo: CIImage, label: String?, ciContext: CIContext) -> CIImage {
    let pw = photo.extent.width
    let ph = photo.extent.height
    let aspect = pw / ph

    let innerW: CGFloat
    let innerH: CGFloat
    if aspect >= 1.0 {
        innerW = 860
        innerH = round(innerW / aspect)
    } else {
        innerH = 980
        innerW = min(820, round(innerH * aspect))
    }

    let padSide: CGFloat = 34
    let padTop: CGFloat = 34
    let padBottom: CGFloat = 112
    let cardW = innerW + padSide * 2
    let cardH = innerH + padTop + padBottom
    let margin: CGFloat = 90

    let totalW = Int(cardW + margin * 2)
    let totalH = Int(cardH + margin * 2)

    let scaleX = innerW / pw
    let scaleY = innerH / ph
    let scaledPhoto = photo.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
    guard let photoCG = ciContext.createCGImage(scaledPhoto, from: CGRect(x: 0, y: 0, width: innerW, height: innerH)) else {
        return photo
    }

    return createRGBAImage(width: totalW, height: totalH) { ctx in
        let cardRect = CGRect(x: margin, y: margin, width: cardW, height: cardH)
        let path = CGPath(roundedRect: cardRect, cornerWidth: 10, cornerHeight: 10, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 48, color: NSColor(white: 0.0, alpha: 0.62).cgColor)
        ctx.setFillColor(NSColor(calibratedRed: 0.985, green: 0.972, blue: 0.945, alpha: 0.97).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()

        let imgRect = CGRect(x: margin + padSide, y: margin + padBottom, width: innerW, height: innerH)
        ctx.saveGState()
        let clipPath = CGPath(roundedRect: imgRect, cornerWidth: 4, cornerHeight: 4, transform: nil)
        ctx.addPath(clipPath)
        ctx.clip()
        ctx.draw(photoCG, in: imgRect)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.setStrokeColor(NSColor(calibratedRed: 0.75, green: 0.70, blue: 0.62, alpha: 0.35).cgColor)
        ctx.setLineWidth(1.0)
        ctx.stroke(imgRect)
        ctx.restoreGState()

        if let lbl = label, !lbl.isEmpty {
            let f = makeFont(preferred: ["STSongti-SC-Regular", "Songti SC", "PingFangSC-Light"], size: 28)
            let ink = NSColor(calibratedRed: 0.30, green: 0.25, blue: 0.21, alpha: 0.82)
            drawCenteredText(ctx: ctx, text: lbl, font: f, color: ink, kern: 5.5, centerX: margin + cardW / 2, baselineY: margin + 46, shadowBlur: 0, shadowAlpha: 0)
        }
    }
}

// MARK: - Deterministic Golden Bokeh Particles
struct Particle {
    let x0: Double
    let y0: Double
    let vx: Double
    let vy: Double
    let size: Double
    let phase: Double
    let freq: Double
    let alpha: Double
    let warm: Bool
    let front: Bool
}

func makeParticles(count: Int) -> [Particle] {
    var arr: [Particle] = []
    var seed: UInt64 = 20261224
    func nextRand() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double((seed >> 33) & 0x7FFFFFFF) / Double(0x7FFFFFFF)
    }
    for i in 0..<count {
        arr.append(Particle(
            x0: nextRand(),
            y0: nextRand(),
            vx: (nextRand() - 0.5) * 0.018,
            vy: 0.014 + nextRand() * 0.026,
            size: 16.0 + nextRand() * 54.0,
            phase: nextRand() * Double.pi * 2,
            freq: 0.4 + nextRand() * 0.9,
            alpha: 0.16 + nextRand() * 0.34,
            warm: nextRand() > 0.25,
            front: (i % 4 == 0)
        ))
    }
    return arr
}

// MARK: - Color Grading (Metal CoreImage)
func applyGrade(_ img: CIImage, grade: String, energy: Double, rect: CGRect) -> CIImage {
    var out = img
    let temp: CGFloat
    let tint: CGFloat
    let sat: CGFloat
    let contrast: CGFloat
    let bright: CGFloat
    let bloomIntensity: CGFloat
    let vigIntensity: CGFloat

    switch grade {
    case "warm_nostalgia":
        temp = 6150; tint = 4; sat = 1.04; contrast = 1.04; bright = 0.01
        bloomIntensity = 0.16; vigIntensity = 0.65
    case "golden_radiant":
        temp = 5950; tint = 6; sat = 1.11; contrast = 1.07; bright = 0.025 + CGFloat(energy) * 0.018
        bloomIntensity = 0.24 + CGFloat(energy) * 0.12; vigIntensity = 0.55
    case "film_memory":
        temp = 6100; tint = 5; sat = 0.96; contrast = 1.02; bright = 0.015
        bloomIntensity = 0.18; vigIntensity = 0.72
    case "tender_mood":
        temp = 6850; tint = -4; sat = 0.90; contrast = 1.06; bright = -0.02
        bloomIntensity = 0.14; vigIntensity = 0.92
    case "sunset_finale":
        temp = 5750; tint = 8; sat = 1.13; contrast = 1.08; bright = 0.01
        bloomIntensity = 0.28; vigIntensity = 0.70
    default:
        temp = 6300; tint = 2; sat = 1.04; contrast = 1.04; bright = 0.0
        bloomIntensity = 0.14; vigIntensity = 0.60
    }

    if let tf = CIFilter(name: "CITemperatureAndTint", parameters: [
        kCIInputImageKey: out,
        "inputNeutral": CIVector(x: 6500, y: 0),
        "inputTargetNeutral": CIVector(x: temp, y: tint)
    ]), let o = tf.outputImage { out = o }

    if let cc = CIFilter(name: "CIColorControls", parameters: [
        kCIInputImageKey: out,
        kCIInputSaturationKey: sat,
        kCIInputContrastKey: contrast,
        kCIInputBrightnessKey: bright
    ]), let o = cc.outputImage { out = o }

    if bloomIntensity > 0.01, let bl = CIFilter(name: "CIBloom", parameters: [
        kCIInputImageKey: out.clampedToExtent(),
        kCIInputRadiusKey: 16.0,
        kCIInputIntensityKey: bloomIntensity
    ]), let bo = bl.outputImage {
        out = bo.cropped(to: rect)
    }

    if let vig = CIFilter(name: "CIVignette", parameters: [
        kCIInputImageKey: out,
        kCIInputIntensityKey: vigIntensity,
        kCIInputRadiusKey: 1.55
    ]), let vo = vig.outputImage { out = vo }

    return out.cropped(to: rect)
}

func alphaMultiply(_ img: CIImage, alpha: Double) -> CIImage {
    let a = clamp(alpha, 0.0, 1.0)
    if a >= 0.999 { return img }
    let f = CIFilter(name: "CIColorMatrix", parameters: [
        kCIInputImageKey: img,
        "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(a))
    ])!
    return f.outputImage ?? img
}

func transformCover(_ img: CIImage, imgW: Double, imgH: Double, outW: Double, outH: Double, fx: Double, fy: Double, zoom: Double, panX: Double, panY: Double) -> CIImage {
    let baseScale = max(outW / imgW, outH / imgH)
    let scale = baseScale * zoom
    let scaledW = imgW * scale
    let scaledH = imgH * scale

    let fCI_x = fx * scaledW
    let fCI_y = (1.0 - fy) * scaledH
    let targetX = outW * (0.50 + panX)
    let targetY = outH * (0.56 + panY)

    var tx = targetX - fCI_x
    var ty = targetY - fCI_y

    tx = clamp(tx, outW - scaledW, 0.0)
    ty = clamp(ty, outH - scaledH, 0.0)

    let tr = CGAffineTransform(scaleX: CGFloat(scale), y: CGFloat(scale))
        .concatenating(CGAffineTransform(translationX: CGFloat(tx), y: CGFloat(ty)))
    return img.transformed(by: tr)
}

func renderBokehLayer(particles: [Particle], frontOnly: Bool, t: Double, energy: Double, warmOrb: CIImage, coolOrb: CIImage, outW: Double, outH: Double, opacityScale: Double) -> CIImage? {
    var acc: CIImage? = nil
    for p in particles where p.front == frontOnly {
        let px = (p.x0 + p.vx * t).truncatingRemainder(dividingBy: 1.0)
        let normX = px < 0 ? px + 1.0 : px
        let py = (p.y0 + p.vy * t).truncatingRemainder(dividingBy: 1.0)
        let normY = py < 0 ? py + 1.0 : py

        let twinkle = 0.45 + 0.55 * sin(t * p.freq + p.phase)
        let alpha = p.alpha * twinkle * (0.75 + 0.45 * energy) * opacityScale
        if alpha < 0.03 { continue }

        let orb = p.warm ? warmOrb : coolOrb
        let scale = p.size / Double(orb.extent.width)
        let cx = normX * outW - p.size * 0.5
        let cy = normY * outH - p.size * 0.5
        var placed = orb.transformed(by: CGAffineTransform(scaleX: CGFloat(scale), y: CGFloat(scale))
            .concatenating(CGAffineTransform(translationX: CGFloat(cx), y: CGFloat(cy))))
        placed = alphaMultiply(placed, alpha: alpha)
        if let cur = acc {
            acc = CIFilter(name: "CIAdditionCompositing", parameters: [
                kCIInputImageKey: placed,
                kCIInputBackgroundImageKey: cur
            ])?.outputImage ?? placed.composited(over: cur)
        } else {
            acc = placed
        }
    }
    return acc
}

// MARK: - Main Renderer
func runRenderer(configPath: String) throws {
    let t0 = Date()
    let data = try Data(contentsOf: URL(fileURLWithPath: configPath))
    let cfg = try JSONDecoder().decode(TimelineConfig.self, from: data)
    let afData = try Data(contentsOf: URL(fileURLWithPath: cfg.audio_features_path))
    let af = try JSONDecoder().decode(AudioFeatures.self, from: afData)

    let W = cfg.width
    let H = cfg.height
    let outW = Double(W)
    let outH = Double(H)
    let outRect = CGRect(x: 0, y: 0, width: W, height: H)

    guard let mtlDevice = MTLCreateSystemDefaultDevice() else {
        fatalError("Metal device unavailable")
    }
    let ciContext = CIContext(mtlDevice: mtlDevice, options: [
        .workingColorSpace: CGColorSpaceCreateDeviceRGB(),
        .cacheIntermediates: false
    ])
    print("Metal GPU Renderer initialized on \(mtlDevice.name) (\(W)x\(H) @ \(cfg.fps)fps, \(cfg.total_frames) frames)")

    var photoCache: [String: LoadedPhoto] = [:]
    for (key, pcfg) in cfg.photos {
        guard let rawCI = CIImage(contentsOf: URL(fileURLWithPath: pcfg.path), options: [.applyOrientationProperty: true]) else {
            fatalError("Cannot load photo: \(pcfg.path)")
        }
        let ext = rawCI.extent
        let zeroed = rawCI.transformed(by: CGAffineTransform(translationX: -ext.origin.x, y: -ext.origin.y))
        let maxDim = max(Double(ext.width), Double(ext.height))
        let downScale = min(1.0, 2200.0 / maxDim)
        let scaled = downScale < 0.999 ? zeroed.transformed(by: CGAffineTransform(scaleX: CGFloat(downScale), y: CGFloat(downScale))) : zeroed
        let bakedExt = CGRect(x: 0, y: 0, width: round(scaled.extent.width), height: round(scaled.extent.height))
        let bakedCG = ciContext.createCGImage(scaled, from: bakedExt)!
        let fullCI = CIImage(cgImage: bakedCG)

        var maskCI: CIImage
        if let rawMask = CIImage(contentsOf: URL(fileURLWithPath: pcfg.mask_path)) {
            let mExt = rawMask.extent
            let mZero = rawMask.transformed(by: CGAffineTransform(translationX: -mExt.origin.x, y: -mExt.origin.y))
            let sx = bakedExt.width / mExt.width
            let sy = bakedExt.height / mExt.height
            let mScaled = mZero.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            let mFeathered = mScaled.clampedToExtent().applyingGaussianBlur(sigma: 1.5).cropped(to: bakedExt)
            let mAlpha = CIFilter(name: "CIMaskToAlpha", parameters: [kCIInputImageKey: mFeathered])!.outputImage!.cropped(to: bakedExt)
            let mCG = ciContext.createCGImage(mAlpha, from: bakedExt)!
            maskCI = CIImage(cgImage: mCG)
        } else {
            maskCI = CIImage(color: CIColor.white).cropped(to: bakedExt)
        }

        let transparentBg = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: bakedExt)
        let fgRaw = CIFilter(name: "CIBlendWithAlphaMask", parameters: [
            kCIInputImageKey: fullCI,
            kCIInputBackgroundImageKey: transparentBg,
            kCIInputMaskImageKey: maskCI
        ])!.outputImage!.cropped(to: bakedExt)
        let fgCG = ciContext.createCGImage(fgRaw, from: bakedExt)!
        let fgCutout = CIImage(cgImage: fgCG)

        var blurs: [Int: CIImage] = [:]
        for sigma in [10, 34] {
            let bRaw = fullCI.clampedToExtent().applyingGaussianBlur(sigma: Double(sigma)).cropped(to: bakedExt)
            let bCG = ciContext.createCGImage(bRaw, from: bakedExt)!
            blurs[sigma] = CIImage(cgImage: bCG)
        }

        photoCache[key] = LoadedPhoto(
            full: fullCI,
            mask: maskCI,
            fgCutout: fgCutout,
            bgBlurredCache: blurs,
            width: Double(bakedExt.width),
            height: Double(bakedExt.height),
            focalX: pcfg.focal_x,
            focalY: pcfg.focal_y
        )
    }
    print("Loaded & cached \(photoCache.count) photos + Vision foreground cutouts in \(String(format: "%.1f", Date().timeIntervalSince(t0)))s")

    var filmCardCache: [String: CIImage] = [:]
    for s in cfg.shots where s.style == "filmcard" {
        if let lp = photoCache[s.photo] {
            filmCardCache[s.id] = makeFilmCardFrame(photo: lp.full, label: s.card_label, ciContext: ciContext)
        }
    }

    let scrimImg = makeScrimGradient(width: W, height: H)
    let warmOrb = makeSoftOrb(size: 128, r: 1.0, g: 0.87, b: 0.62)
    let coolOrb = makeSoftOrb(size: 128, r: 0.88, g: 0.92, b: 1.0)
    let lightLeakTex = makeLightLeakTexture(width: W, height: H)
    let particles = makeParticles(count: 26)
    let titleImg = renderTitleCard(
        title: cfg.title_card.title,
        subtitle: cfg.title_card.subtitle,
        cyRatio: cfg.title_card.cy_ratio ?? 0.73,
        width: W, height: H
    )
    let closingImg = renderClosingCard(
        line1: cfg.closing_card.line1,
        line2: cfg.closing_card.line2,
        cyRatio: cfg.closing_card.cy_ratio ?? 0.71,
        width: W, height: H
    )
    let lyricImgs: [CIImage] = cfg.lyrics.map {
        renderLyricOverlay(text: $0.text, isChorus: $0.chorus ?? false, width: W, height: H)
    }

    let outURL = URL(fileURLWithPath: cfg.output_video_path)
    try? FileManager.default.removeItem(at: outURL)
    let writer = try AVAssetWriter(outputURL: outURL, fileType: .mp4)
    let videoSettings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: W,
        AVVideoHeightKey: H,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 16_000_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            AVVideoMaxKeyFrameIntervalKey: cfg.fps * 2
        ]
    ]
    let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
    writerInput.expectsMediaDataInRealTime = false
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: writerInput,
        sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: W,
            kCVPixelBufferHeightKey as String: H,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ]
    )
    writer.add(writerInput)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)

    let renderShot: (ShotConfig, Double, Double, Double) -> CIImage = { shot, t, energy, bass in
        let lp = photoCache[shot.photo]!
        let dur = max(0.01, shot.end - shot.start)
        let u = clamp((t - shot.start) / dur, 0.0, 1.0)
        let eu = easeInOutSine(u)
        let fx = shot.focal_x_override ?? lp.focalX
        let fy = shot.focal_y_override ?? lp.focalY

        let beatPulse = (shot.grade == "golden_radiant" || shot.grade == "sunset_finale") ? (bass * 0.008) : 0.0
        let zoom = lerp(shot.z0, shot.z1, eu) + beatPulse
        let panX = lerp(shot.px0, shot.px1, eu)
        let panY = lerp(shot.py0, shot.py1, eu)

        var frameImg: CIImage

        if shot.style == "parallax" {
            let bgTex = lp.bgBlurredCache[10] ?? lp.full
            let pDepth = shot.parallax
            let bgZoom = max(1.01, zoom - pDepth * (0.35 + 0.65 * eu))
            let fgZoom = zoom + pDepth * (0.35 + 0.65 * eu)
            let bgPanX = panX * 0.55
            let bgPanY = panY * 0.55
            let fgPanX = panX * 1.15
            let fgPanY = panY * 1.15

            let bgLayer = transformCover(bgTex, imgW: lp.width, imgH: lp.height, outW: outW, outH: outH, fx: fx, fy: fy, zoom: bgZoom, panX: bgPanX, panY: bgPanY).cropped(to: outRect)
            let fgLayer = transformCover(lp.fgCutout, imgW: lp.width, imgH: lp.height, outW: outW, outH: outH, fx: fx, fy: fy, zoom: fgZoom, panX: fgPanX, panY: fgPanY).cropped(to: outRect)

            var composed = bgLayer
            if let midDust = renderBokehLayer(particles: particles, frontOnly: false, t: t, energy: energy, warmOrb: warmOrb, coolOrb: coolOrb, outW: outW, outH: outH, opacityScale: 0.72) {
                composed = CIFilter(name: "CIScreenBlendMode", parameters: [
                    kCIInputImageKey: midDust.cropped(to: outRect),
                    kCIInputBackgroundImageKey: composed
                ])?.outputImage?.cropped(to: outRect) ?? composed
            }
            frameImg = fgLayer.composited(over: composed).cropped(to: outRect)

        } else if shot.style == "filmcard" {
            let bgTex = lp.bgBlurredCache[34] ?? lp.full
            var bgLayer = transformCover(bgTex, imgW: lp.width, imgH: lp.height, outW: outW, outH: outH, fx: 0.5, fy: 0.5, zoom: 1.12 + 0.04 * eu, panX: -panX * 0.5, panY: 0).cropped(to: outRect)
            if let cc = CIFilter(name: "CIColorControls", parameters: [
                kCIInputImageKey: bgLayer,
                kCIInputBrightnessKey: -0.18,
                kCIInputSaturationKey: 0.88
            ]), let o = cc.outputImage { bgLayer = o }

            if let midDust = renderBokehLayer(particles: particles, frontOnly: false, t: t, energy: energy, warmOrb: warmOrb, coolOrb: coolOrb, outW: outW, outH: outH, opacityScale: 0.90) {
                bgLayer = CIFilter(name: "CIScreenBlendMode", parameters: [
                    kCIInputImageKey: midDust.cropped(to: outRect),
                    kCIInputBackgroundImageKey: bgLayer
                ])?.outputImage?.cropped(to: outRect) ?? bgLayer
            }

            if let card = filmCardCache[shot.id] {
                let cw = Double(card.extent.width)
                let ch = Double(card.extent.height)
                let cardScale = lerp(shot.z0, shot.z1, eu) + beatPulse * 0.5
                let deg = lerp(shot.card_tilt0 ?? -1.2, shot.card_tilt1 ?? 1.0, eu)
                let rad = deg * Double.pi / 180.0
                let floatY = sin(u * Double.pi) * 14.0
                let cx = outW * (0.50 + panX * 0.35)
                let cy = outH * 0.56 + floatY

                let tr = CGAffineTransform(translationX: CGFloat(-cw/2), y: CGFloat(-ch/2))
                    .concatenating(CGAffineTransform(scaleX: CGFloat(cardScale), y: CGFloat(cardScale)))
                    .concatenating(CGAffineTransform(rotationAngle: CGFloat(rad)))
                    .concatenating(CGAffineTransform(translationX: CGFloat(cx), y: CGFloat(cy)))
                let placedCard = card.transformed(by: tr)
                frameImg = placedCard.composited(over: bgLayer).cropped(to: outRect)
            } else {
                frameImg = bgLayer
            }
        } else {
            frameImg = transformCover(lp.full, imgW: lp.width, imgH: lp.height, outW: outW, outH: outH, fx: fx, fy: fy, zoom: zoom, panX: panX, panY: panY).cropped(to: outRect)
        }

        frameImg = applyGrade(frameImg, grade: shot.grade, energy: energy, rect: outRect)
        return frameImg
    }

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    var smoothedEnergy = 0.3
    var smoothedBass = 0.2
    let renderStart = Date()

    for f in 0..<cfg.total_frames {
        autoreleasepool {
            let t = Double(f) / Double(cfg.fps)
            let rawE = f < af.rms.count ? af.rms[f] : 0.0
            let rawB = f < af.bass.count ? af.bass[f] : 0.0
            smoothedEnergy = smoothedEnergy * 0.84 + rawE * 0.16
            smoothedBass = smoothedBass * 0.80 + rawB * 0.20

            let active = cfg.shots.filter { t >= $0.start && t <= $0.end }
            var finalImg: CIImage

            if active.isEmpty {
                let fallback = cfg.shots.last!
                finalImg = renderShot(fallback, fallback.end, smoothedEnergy, smoothedBass)
            } else if active.count == 1 {
                finalImg = renderShot(active[0], t, smoothedEnergy, smoothedBass)
            } else {
                let prevShot = active[0]
                let nextShot = active[1]
                let transDur = max(0.05, min(nextShot.trans_dur, prevShot.end - nextShot.start))
                let rawP = clamp((t - nextShot.start) / transDur, 0.0, 1.0)
                let p = smoothstep(rawP)

                var imgA = renderShot(prevShot, t, smoothedEnergy, smoothedBass)
                var imgB = renderShot(nextShot, t, smoothedEnergy, smoothedBass)

                switch nextShot.trans {
                case "blurfade":
                    let blurAmt = sin(rawP * Double.pi) * 16.0
                    if blurAmt > 0.5 {
                        imgA = imgA.clampedToExtent().applyingGaussianBlur(sigma: blurAmt).cropped(to: outRect)
                        imgB = imgB.clampedToExtent().applyingGaussianBlur(sigma: blurAmt).cropped(to: outRect)
                    }
                    finalImg = alphaMultiply(imgB, alpha: p).composited(over: imgA).cropped(to: outRect)

                case "zoomfade":
                    let zOut = 1.0 + 0.06 * easeOutCubic(rawP)
                    let zIn = 1.06 - 0.06 * easeOutCubic(rawP)
                    let trA = CGAffineTransform(translationX: -CGFloat(outW/2), y: -CGFloat(outH/2))
                        .concatenating(CGAffineTransform(scaleX: CGFloat(zOut), y: CGFloat(zOut)))
                        .concatenating(CGAffineTransform(translationX: CGFloat(outW/2), y: CGFloat(outH/2)))
                    let trB = CGAffineTransform(translationX: -CGFloat(outW/2), y: -CGFloat(outH/2))
                        .concatenating(CGAffineTransform(scaleX: CGFloat(zIn), y: CGFloat(zIn)))
                        .concatenating(CGAffineTransform(translationX: CGFloat(outW/2), y: CGFloat(outH/2)))
                    imgA = imgA.transformed(by: trA).cropped(to: outRect)
                    imgB = imgB.transformed(by: trB).cropped(to: outRect)
                    finalImg = alphaMultiply(imgB, alpha: p).composited(over: imgA).cropped(to: outRect)

                case "lightleak":
                    finalImg = alphaMultiply(imgB, alpha: p).composited(over: imgA).cropped(to: outRect)
                    let flareAlpha = sin(rawP * Double.pi) * 0.68
                    if flareAlpha > 0.02 {
                        let shiftX = (rawP - 0.5) * 180.0
                        let leak = alphaMultiply(
                            lightLeakTex.transformed(by: CGAffineTransform(translationX: CGFloat(shiftX), y: 0)),
                            alpha: flareAlpha
                        ).cropped(to: outRect)
                        finalImg = CIFilter(name: "CIScreenBlendMode", parameters: [
                            kCIInputImageKey: leak,
                            kCIInputBackgroundImageKey: finalImg
                        ])?.outputImage?.cropped(to: outRect) ?? finalImg
                    }

                default:
                    finalImg = alphaMultiply(imgB, alpha: p).composited(over: imgA).cropped(to: outRect)
                }
            }

            if let fgDust = renderBokehLayer(particles: particles, frontOnly: true, t: t, energy: smoothedEnergy, warmOrb: warmOrb, coolOrb: coolOrb, outW: outW, outH: outH, opacityScale: 0.45) {
                finalImg = CIFilter(name: "CIScreenBlendMode", parameters: [
                    kCIInputImageKey: fgDust.cropped(to: outRect),
                    kCIInputBackgroundImageKey: finalImg
                ])?.outputImage?.cropped(to: outRect) ?? finalImg
            }

            if t < 0.8 {
                let lift = lerp(-0.14, 0.0, easeOutCubic(t / 0.8))
                if let cc = CIFilter(name: "CIColorControls", parameters: [
                    kCIInputImageKey: finalImg,
                    kCIInputBrightnessKey: lift
                ]), let o = cc.outputImage { finalImg = o }
            }

            finalImg = scrimImg.composited(over: finalImg).cropped(to: outRect)

            if t >= cfg.title_card.start && t <= cfg.title_card.end {
                let fadeIn = easeOutCubic((t - cfg.title_card.start) / 1.1)
                let fadeOut = easeOutCubic((cfg.title_card.end - t) / 1.2)
                let alpha = min(fadeIn, fadeOut)
                let dy = (1.0 - fadeIn) * 16.0
                let placed = alphaMultiply(titleImg.transformed(by: CGAffineTransform(translationX: 0, y: CGFloat(-dy))), alpha: alpha)
                finalImg = placed.composited(over: finalImg).cropped(to: outRect)
            }

            for (idx, lyr) in cfg.lyrics.enumerated() {
                if t >= lyr.start && t <= lyr.end {
                    let fadeIn = easeOutCubic((t - lyr.start) / 0.35)
                    let fadeOut = easeOutCubic((lyr.end - t) / 0.30)
                    let alpha = min(fadeIn, fadeOut)
                    let dy = (1.0 - fadeIn) * 14.0
                    let placed = alphaMultiply(lyricImgs[idx].transformed(by: CGAffineTransform(translationX: 0, y: CGFloat(-dy))), alpha: alpha)
                    finalImg = placed.composited(over: finalImg).cropped(to: outRect)
                }
            }

            if t >= cfg.closing_card.start {
                let alpha = easeOutCubic((t - cfg.closing_card.start) / 1.4)
                let placed = alphaMultiply(closingImg, alpha: alpha)
                finalImg = placed.composited(over: finalImg).cropped(to: outRect)
            }

            let progress = clamp(t / (Double(cfg.total_frames) / Double(cfg.fps)), 0.0, 1.0)
            let barLeft = outW * 0.14
            let barW = outW * 0.72
            let barY = 74.0
            let trackBg = CIImage(color: CIColor(red: 1, green: 0.96, blue: 0.90, alpha: 0.16))
                .cropped(to: CGRect(x: barLeft, y: barY, width: barW, height: 2.0))
            let trackFg = CIImage(color: CIColor(red: 0.99, green: 0.86, blue: 0.60, alpha: 0.62))
                .cropped(to: CGRect(x: barLeft, y: barY, width: max(2.0, barW * progress), height: 2.5))
            finalImg = trackBg.composited(over: finalImg).cropped(to: outRect)
            finalImg = trackFg.composited(over: finalImg).cropped(to: outRect)

            while !writerInput.isReadyForMoreMediaData {
                Thread.sleep(forTimeInterval: 0.002)
            }
            var pxBuf: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, adaptor.pixelBufferPool!, &pxBuf)
            guard let pb = pxBuf else { fatalError("Failed to allocate pixel buffer at frame \(f)") }
            ciContext.render(finalImg, to: pb, bounds: outRect, colorSpace: colorSpace)
            let pts = CMTime(value: CMTimeValue(f), timescale: CMTimeScale(cfg.fps))
            adaptor.append(pb, withPresentationTime: pts)

            if f % 600 == 0 || f == cfg.total_frames - 1 {
                let elapsed = Date().timeIntervalSince(renderStart)
                let fpsSpeed = Double(f + 1) / max(0.01, elapsed)
                print(String(format: "Rendered frame %4d / %d (%.1f%%) | %.1f fps | elapsed %.1fs",
                             f + 1, cfg.total_frames, Double(f + 1) / Double(cfg.total_frames) * 100.0, fpsSpeed, elapsed))
            }
        }
    }

    writerInput.markAsFinished()
    let sem = DispatchSemaphore(value: 0)
    writer.finishWriting { sem.signal() }
    sem.wait()
    if writer.status != .completed {
        fatalError("AVAssetWriter failed: \(String(describing: writer.error))")
    }
    print("DONE! Total render time: \(String(format: "%.1f", Date().timeIntervalSince(t0)))s -> \(cfg.output_video_path)")
}

let args = CommandLine.arguments
if args.count < 2 {
    print("Usage: mv_renderer <mv_timeline.json>")
    exit(1)
}
try runRenderer(configPath: args[1])
