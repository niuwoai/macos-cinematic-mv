import Foundation
import AVFoundation
import CoreImage
import CoreGraphics
import CoreText
import AppKit
import Metal

// MARK: - Data Models
struct CinemaFrameShot: Codable {
    let id: String
    let clip: String
    let film_tag: String?
    let in_sec: Double
    let start: Double
    let end: Double
    let speed: Double
    let focus_x0: Double
    let focus_x1: Double
    let zoom0: Double
    let zoom1: Double
    let trim_bottom: Double
    let trim_top: Double
    let grade: String
    let trans: String
    let trans_dur: Double
}

struct QuoteItem: Codable {
    let start: Double
    let end: Double
    let zh: String
    let en: String
    let highlight: Bool?
}

struct TitleCardConfig: Codable {
    let start: Double
    let end: Double
    let title: String
    let subtitle: String
    let cy_ratio: Double?
    let fade_in_sec: Double?
}

struct ClosingCardConfig: Codable {
    let start: Double
    let end: Double
    let line1: String
    let line2: String
    let cta_line: String?
    let cy_ratio: Double?
}

struct CinemaFrameTimeline: Codable {
    let width: Int
    let height: Int
    let fps: Int
    let total_frames: Int
    let audio_features_path: String
    let output_video_path: String
    let header_eyebrow: String?
    let shots: [CinemaFrameShot]
    let quotes: [QuoteItem]
    let title_card: TitleCardConfig
    let closing_card: ClosingCardConfig
}

@inline(__always) func clamp(_ x: Double, _ a: Double, _ b: Double) -> Double { min(b, max(a, x)) }
@inline(__always) func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
@inline(__always) func smoothstep(_ t: Double) -> Double {
    let u = clamp(t, 0, 1); return u * u * (3 - 2 * u)
}
@inline(__always) func easeOutCubic(_ t: Double) -> Double {
    let u = clamp(t, 0, 1); return 1.0 - pow(1.0 - u, 3.0)
}
@inline(__always) func easeInOutSine(_ t: Double) -> Double {
    let u = clamp(t, 0, 1); return 0.5 - 0.5 * cos(Double.pi * u)
}

// MARK: - Hardware Video Streamer
class ShotVideoReader {
    let shot: CinemaFrameShot
    private var reader: AVAssetReader?
    private var output: AVAssetReaderTrackOutput?
    private var lastImage: CIImage?
    private var nextImage: CIImage?
    private var nextPTS: Double = -1.0
    private var finished = false

    init(shot: CinemaFrameShot) {
        self.shot = shot
        setup()
    }

    private func setup() {
        let asset = AVURLAsset(url: URL(fileURLWithPath: shot.clip))
        guard let track = asset.tracks(withMediaType: .video).first else { return }
        guard let r = try? AVAssetReader(asset: asset) else { return }
        let dur = (shot.end - shot.start) * shot.speed + 1.5
        r.timeRange = CMTimeRange(
            start: CMTime(seconds: max(0.0, shot.in_sec - 0.1), preferredTimescale: 600),
            duration: CMTime(seconds: dur, preferredTimescale: 600)
        )
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ])
        out.alwaysCopiesSampleData = false
        if r.canAdd(out) {
            r.add(out)
            r.startReading()
            self.reader = r
            self.output = out
        }
    }

    private func pullNext() -> Bool {
        guard !finished, let out = output else { return false }
        if let sb = out.copyNextSampleBuffer(), let pb = CMSampleBufferGetImageBuffer(sb) {
            let pts = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sb))
            lastImage = nextImage ?? CIImage(cvPixelBuffer: pb)
            nextImage = CIImage(cvPixelBuffer: pb)
            nextPTS = pts
            return true
        } else {
            finished = true
            return false
        }
    }

    func frame(atSourceSec targetSec: Double) -> CIImage? {
        if nextImage == nil { _ = pullNext() }
        while !finished && nextPTS < targetSec {
            if !pullNext() { break }
        }
        return nextImage ?? lastImage
    }

    func close() {
        reader?.cancelReading()
        reader = nil; output = nil; lastImage = nil; nextImage = nil
    }
}

// MARK: - CoreGraphics & CoreText Helpers
func createRGBAImage(width: Int, height: Int, draw: (CGContext) -> Void) -> CIImage {
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.setShouldSmoothFonts(true)
    draw(ctx)
    return CIImage(cgImage: ctx.makeImage()!)
}

func makeFont(preferred: [String], size: CGFloat) -> NSFont {
    for name in preferred {
        if let f = NSFont(name: name, size: size) { return f }
    }
    return NSFont.systemFont(ofSize: size, weight: .light)
}

func drawCenteredText(ctx: CGContext, text: String, font: NSFont, color: NSColor, kern: CGFloat, centerX: CGFloat, baselineY: CGFloat, shadowBlur: CGFloat = 14, shadowAlpha: CGFloat = 0.85) {
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .kern: kern]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
    let x = centerX - bounds.width / 2.0 - bounds.origin.x
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: shadowBlur, color: NSColor(white: 0, alpha: shadowAlpha).cgColor)
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: x, y: baselineY)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

func wrapChinese(_ s: String, maxChars: Int) -> [String] {
    if s.count <= maxChars { return [s] }
    let seps: [Character] = ["，", "。", "！", "—", "；", "、"]
    let arr = Array(s)
    let mid = arr.count / 2
    var bestIdx: Int? = nil
    var bestDist = 999
    for (i, ch) in arr.enumerated() where seps.contains(ch) {
        let d = abs(i - mid)
        if i >= 4 && i <= arr.count - 4 && d < bestDist {
            bestDist = d; bestIdx = i
        }
    }
    if let idx = bestIdx {
        return [String(arr[0...idx]).trimmingCharacters(in: .whitespaces),
                String(arr[(idx+1)...]).trimmingCharacters(in: .whitespaces)]
    }
    return [String(arr[0..<mid]), String(arr[mid...])]
}

// Ambient theater frame overlay: soft vignette above/below cinema window + hairline gold border
func makeCinemaWindowFrame(width: Int, height: Int, winRect: CGRect) -> CIImage {
    return createRGBAImage(width: width, height: height) { ctx in
        let cs = CGColorSpaceCreateDeviceRGB()
        let topColors: [CGFloat] = [0.02, 0.02, 0.03, 0.72, 0.02, 0.02, 0.03, 0.22]
        if let g = CGGradient(colorSpace: cs, colorComponents: topColors, locations: [0.0, 1.0], count: 2) {
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: CGFloat(height)), end: CGPoint(x: 0, y: winRect.maxY), options: [])
        }
        let botColors: [CGFloat] = [0.02, 0.02, 0.03, 0.80, 0.02, 0.02, 0.03, 0.25]
        if let g = CGGradient(colorSpace: cs, colorComponents: botColors, locations: [0.0, 1.0], count: 2) {
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: winRect.minY), options: [])
        }
        let shColors: [CGFloat] = [0, 0, 0, 0.75, 0, 0, 0, 0.0]
        if let gs = CGGradient(colorSpace: cs, colorComponents: shColors, locations: [0.0, 1.0], count: 2) {
            ctx.drawLinearGradient(gs, start: CGPoint(x: 0, y: winRect.minY), end: CGPoint(x: 0, y: winRect.minY - 46), options: [])
            ctx.drawLinearGradient(gs, start: CGPoint(x: 0, y: winRect.maxY), end: CGPoint(x: 0, y: winRect.maxY + 46), options: [])
        }
        ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.86, blue: 0.64, alpha: 0.34).cgColor)
        ctx.fill(CGRect(x: 0, y: winRect.maxY, width: CGFloat(width), height: 1.5))
        ctx.fill(CGRect(x: 0, y: winRect.minY - 1.5, width: CGFloat(width), height: 1.5))
    }
}

// Persistent film header plaque centered cleanly ABOVE the widescreen cinema window
func renderFilmHeader(eyebrow: String?, tag: String, width: Int, winTopY: CGFloat) -> CIImage {
    let stripH = 160
    let img = createRGBAImage(width: width, height: stripH) { ctx in
        let eyebrowFont = makeFont(preferred: ["PingFangSC-Light", "STHeitiSC-Light"], size: 22)
        let filmFont = makeFont(preferred: ["STSongti-SC-Regular", "Songti SC", "STSong"], size: 32)
        let gold = NSColor(calibratedRed: 0.96, green: 0.85, blue: 0.62, alpha: 0.78)
        let ivory = NSColor(calibratedRed: 0.98, green: 0.96, blue: 0.92, alpha: 0.92)
        if let eb = eyebrow, !eb.isEmpty {
            drawCenteredText(ctx: ctx, text: eb, font: eyebrowFont, color: gold, kern: 6.0, centerX: CGFloat(width)/2, baselineY: 96, shadowBlur: 10, shadowAlpha: 0.75)
            drawCenteredText(ctx: ctx, text: tag, font: filmFont, color: ivory, kern: 4.0, centerX: CGFloat(width)/2, baselineY: 40, shadowBlur: 12, shadowAlpha: 0.80)
        } else {
            drawCenteredText(ctx: ctx, text: tag, font: filmFont, color: ivory, kern: 4.0, centerX: CGFloat(width)/2, baselineY: 56, shadowBlur: 12, shadowAlpha: 0.80)
        }
    }
    return img.transformed(by: CGAffineTransform(translationX: 0, y: winTopY + 52))
}

// Dedicated lower-zone quote block cleanly BELOW the widescreen window (never overlaps faces)
func renderLowerQuote(zh: String, en: String, highlight: Bool, width: Int, winMinY: CGFloat) -> CIImage {
    let stripH = 300
    let img = createRGBAImage(width: width, height: stripH) { ctx in
        let zhFont = makeFont(preferred: ["STSongti-SC-Bold", "STSongti-SC-Regular", "Songti SC"], size: highlight ? 45 : 41)
        let subFont = makeFont(preferred: ["PingFangSC-Light", "STSongti-SC-Regular"], size: 26)
        let zhColor = highlight
            ? NSColor(calibratedRed: 1.0, green: 0.97, blue: 0.88, alpha: 0.98)
            : NSColor(calibratedRed: 0.96, green: 0.95, blue: 0.93, alpha: 0.95)
        let subColor = NSColor(calibratedRed: 0.96, green: 0.85, blue: 0.62, alpha: 0.85)

        let zhLines = wrapChinese(zh, maxChars: 16)
        var y: CGFloat = zhLines.count == 2 ? 205 : 175
        for zl in zhLines {
            drawCenteredText(ctx: ctx, text: zl, font: zhFont, color: zhColor, kern: 3.5, centerX: CGFloat(width)/2, baselineY: y, shadowBlur: 14, shadowAlpha: 0.85)
            y -= 60
        }
        if !en.isEmpty {
            ctx.saveGState()
            ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.84, blue: 0.58, alpha: 0.50).cgColor)
            ctx.fill(CGRect(x: CGFloat(width)/2 - 36, y: y + 18, width: 72, height: 1.5))
            ctx.restoreGState()
            drawCenteredText(ctx: ctx, text: en, font: subFont, color: subColor, kern: 3.5, centerX: CGFloat(width)/2, baselineY: y - 22, shadowBlur: 12, shadowAlpha: 0.80)
        }
    }
    let targetY = max(290.0, winMinY - 335.0)
    return img.transformed(by: CGAffineTransform(translationX: 0, y: targetY))
}

func renderHookTitle(title: String, subtitle: String, width: Int, winTopY: CGFloat) -> CIImage {
    let stripH = 240
    let img = createRGBAImage(width: width, height: stripH) { ctx in
        let tFont = makeFont(preferred: ["STSongti-SC-Bold", "STSongti-SC-Regular", "Songti SC"], size: 76)
        let sFont = makeFont(preferred: ["PingFangSC-Light", "STHeitiSC-Light"], size: 28)
        let ivory = NSColor(calibratedRed: 1.0, green: 0.98, blue: 0.93, alpha: 0.99)
        let gold = NSColor(calibratedRed: 0.98, green: 0.86, blue: 0.60, alpha: 0.94)
        if subtitle.isEmpty {
            drawCenteredText(ctx: ctx, text: title, font: tFont, color: ivory, kern: 14.0, centerX: CGFloat(width)/2, baselineY: 90, shadowBlur: 22, shadowAlpha: 0.88)
        } else {
            drawCenteredText(ctx: ctx, text: title, font: tFont, color: ivory, kern: 14.0, centerX: CGFloat(width)/2, baselineY: 122, shadowBlur: 22, shadowAlpha: 0.88)
            ctx.saveGState()
            ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 0.86, blue: 0.58, alpha: 0.78).cgColor)
            ctx.fill(CGRect(x: CGFloat(width)/2 - 110, y: 84, width: 220, height: 1.6))
            ctx.restoreGState()
            drawCenteredText(ctx: ctx, text: subtitle, font: sFont, color: gold, kern: 4.5, centerX: CGFloat(width)/2, baselineY: 36, shadowBlur: 14, shadowAlpha: 0.82)
        }
    }
    return img.transformed(by: CGAffineTransform(translationX: 0, y: winTopY + 70))
}

func renderClosingOverlay(line1: String, line2: String, ctaLine: String?, width: Int, height: Int, winRect: CGRect) -> CIImage {
    return createRGBAImage(width: width, height: height) { ctx in
        let f1 = makeFont(preferred: ["STSongti-SC-Bold", "STSongti-SC-Regular", "Songti SC"], size: 48)
        let f2 = makeFont(preferred: ["PingFangSC-Light", "STHeitiSC-Light"], size: 26)
        let fCta = makeFont(preferred: ["STSongti-SC-Regular", "Songti SC"], size: 30)
        let ivory = NSColor(calibratedRed: 1.0, green: 0.98, blue: 0.93, alpha: 0.98)
        let gold = NSColor(calibratedRed: 0.98, green: 0.86, blue: 0.60, alpha: 0.92)

        let topCy = winRect.maxY + 150
        drawCenteredText(ctx: ctx, text: line1, font: f1, color: ivory, kern: 5.5, centerX: CGFloat(width)/2, baselineY: topCy, shadowBlur: 20, shadowAlpha: 0.85)
        if !line2.isEmpty {
            ctx.saveGState()
            ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 0.86, blue: 0.58, alpha: 0.72).cgColor)
            ctx.fill(CGRect(x: CGFloat(width)/2 - 90, y: topCy - 34, width: 180, height: 1.5))
            ctx.restoreGState()
            drawCenteredText(ctx: ctx, text: line2, font: f2, color: gold, kern: 4.5, centerX: CGFloat(width)/2, baselineY: topCy - 80, shadowBlur: 14, shadowAlpha: 0.82)
        }
        if let cta = ctaLine, !cta.isEmpty {
            drawCenteredText(ctx: ctx, text: cta, font: fCta, color: ivory, kern: 4.0, centerX: CGFloat(width)/2, baselineY: winRect.minY - 170, shadowBlur: 16, shadowAlpha: 0.85)
        }
    }
}

func alphaMultiply(_ img: CIImage, alpha: Double) -> CIImage {
    let a = clamp(alpha, 0, 1)
    if a >= 0.999 { return img }
    return CIFilter(name: "CIColorMatrix", parameters: [
        kCIInputImageKey: img,
        "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(a))
    ])?.outputImage ?? img
}

// MARK: - Ultra-Sharp Lanczos + UnsharpMask Cinema Window Compositor (Zero Hazy Bloom, Zero 3x Digital Zoom)
func composeCinemaFrame(_ raw: CIImage, shot: CinemaFrameShot, u: Double, outW: Double, outH: Double, outRect: CGRect, winRect: CGRect) -> CIImage {
    let ext = raw.extent
    let srcW = Double(ext.width)
    let srcH = Double(ext.height)

    // 1. Trim burned-in subtitles / corner logos cleanly
    let trimB = clamp(shot.trim_bottom, 0.0, 0.22) * srcH
    let trimT = clamp(shot.trim_top, 0.0, 0.22) * srcH
    let usableH = max(10.0, srcH - trimB - trimT)
    let trimmed = raw.cropped(to: CGRect(x: ext.origin.x, y: ext.origin.y + trimB, width: srcW, height: usableH))
        .transformed(by: CGAffineTransform(translationX: -ext.origin.x, y: -(ext.origin.y + trimB)))

    // 2. Ambient color-matched blurred theater backdrop
    let bgScale = max(outW / srcW, outH / usableH)
    let bgCover = trimmed.transformed(by: CGAffineTransform(scaleX: CGFloat(bgScale), y: CGFloat(bgScale)))
        .transformed(by: CGAffineTransform(translationX: CGFloat((outW - srcW * bgScale) * 0.5), y: CGFloat((outH - usableH * bgScale) * 0.5)))
        .cropped(to: outRect)
    var backdrop = bgCover.clampedToExtent().applyingGaussianBlur(sigma: 42.0).cropped(to: outRect)
    if let bgCC = CIFilter(name: "CIColorControls", parameters: [
        kCIInputImageKey: backdrop,
        kCIInputBrightnessKey: -0.28,
        kCIInputSaturationKey: 0.72,
        kCIInputContrastKey: 1.05
    ]), let o = bgCC.outputImage { backdrop = o }

    // 3. Razor-sharp centered widescreen cinema window via CILanczosScaleTransform
    let eu = easeInOutSine(u)
    let microZoom = lerp(1.00, 1.035, eu)
    let winW = Double(winRect.width)
    let winH = Double(winRect.height)
    let fitScale = max(winW / srcW, winH / usableH) * microZoom

    var sharpWin: CIImage
    if let lanczos = CIFilter(name: "CILanczosScaleTransform", parameters: [
        kCIInputImageKey: trimmed,
        kCIInputScaleKey: fitScale,
        kCIInputAspectRatioKey: 1.0
    ]), let lOut = lanczos.outputImage {
        sharpWin = lOut
    } else {
        sharpWin = trimmed.transformed(by: CGAffineTransform(scaleX: CGFloat(fitScale), y: CGFloat(fitScale)))
    }

    let swW = Double(sharpWin.extent.width)
    let swH = Double(sharpWin.extent.height)
    let tx = Double(winRect.origin.x) + (winW - swW) * 0.5
    let ty = Double(winRect.origin.y) + (winH - swH) * 0.5
    sharpWin = sharpWin.transformed(by: CGAffineTransform(translationX: CGFloat(tx), y: CGFloat(ty))).cropped(to: winRect)

    // 4. Blu-ray sharpening + micro-contrast (NO CIBloom)
    if let sh = CIFilter(name: "CISharpenLuminance", parameters: [
        kCIInputImageKey: sharpWin,
        kCIInputSharpnessKey: 0.55
    ]), let o = sh.outputImage { sharpWin = o }

    if let um = CIFilter(name: "CIUnsharpMask", parameters: [
        kCIInputImageKey: sharpWin,
        kCIInputRadiusKey: 1.25,
        kCIInputIntensityKey: 0.40
    ]), let o = um.outputImage { sharpWin = o }

    let temp: CGFloat
    let sat: CGFloat
    switch shot.grade {
    case "golden_ballroom": temp = 6050; sat = 1.10
    case "twilight_magic":  temp = 6350; sat = 1.10
    case "sky_horizon":     temp = 6600; sat = 1.06
    case "iceland_vivid":   temp = 6500; sat = 1.08
    case "pacific_hope":    temp = 6300; sat = 1.08
    default:                temp = 6250; sat = 1.07
    }
    if let tf = CIFilter(name: "CITemperatureAndTint", parameters: [
        kCIInputImageKey: sharpWin,
        "inputNeutral": CIVector(x: 6500, y: 0),
        "inputTargetNeutral": CIVector(x: temp, y: 2)
    ]), let o = tf.outputImage { sharpWin = o }

    if let cc = CIFilter(name: "CIColorControls", parameters: [
        kCIInputImageKey: sharpWin,
        kCIInputSaturationKey: sat,
        kCIInputContrastKey: 1.07,
        kCIInputBrightnessKey: 0.015
    ]), let o = cc.outputImage { sharpWin = o }

    sharpWin = sharpWin.cropped(to: winRect)
    return sharpWin.composited(over: backdrop).cropped(to: outRect)
}

func runCinemaFrameRenderer(configPath: String, outVideoOverride: String?) throws {
    let t0 = Date()
    let cfg = try JSONDecoder().decode(CinemaFrameTimeline.self, from: Data(contentsOf: URL(fileURLWithPath: configPath)))
    let outVideo = outVideoOverride ?? cfg.output_video_path

    let W = cfg.width; let H = cfg.height
    let outW = Double(W); let outH = Double(H)
    let outRect = CGRect(x: 0, y: 0, width: W, height: H)
    // Centered widescreen cinema window (1080 x 560, ~1.93:1)
    let winRect = CGRect(x: 0, y: 740, width: W, height: 560)

    guard let mtlDevice = MTLCreateSystemDefaultDevice() else { fatalError("Metal device unavailable") }
    let ciContext = CIContext(mtlDevice: mtlDevice, options: [
        .workingColorSpace: CGColorSpaceCreateDeviceRGB(),
        .cacheIntermediates: false
    ])
    print("Metal Ultra-Sharp Cinema-Frame Renderer on \(mtlDevice.name) (\(W)x\(H) @ \(cfg.fps)fps, \(cfg.total_frames) frames)")

    let frameOverlay = makeCinemaWindowFrame(width: W, height: H, winRect: winRect)
    let hookTitleImg = renderHookTitle(title: cfg.title_card.title, subtitle: cfg.title_card.subtitle, width: W, winTopY: winRect.maxY)
    let closingOverlay = renderClosingOverlay(line1: cfg.closing_card.line1, line2: cfg.closing_card.line2, ctaLine: cfg.closing_card.cta_line, width: W, height: H, winRect: winRect)
    let quoteImgs = cfg.quotes.map { renderLowerQuote(zh: $0.zh, en: $0.en, highlight: $0.highlight ?? false, width: W, winMinY: winRect.minY) }
    var headerImgs: [String: CIImage] = [:]
    for s in cfg.shots {
        if let tag = s.film_tag, !tag.isEmpty, headerImgs[tag] == nil {
            headerImgs[tag] = renderFilmHeader(eyebrow: cfg.header_eyebrow, tag: tag, width: W, winTopY: winRect.maxY)
        }
    }

    let outURL = URL(fileURLWithPath: outVideo)
    try? FileManager.default.removeItem(at: outURL)
    let writer = try AVAssetWriter(outputURL: outURL, fileType: .mp4)
    let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: W,
        AVVideoHeightKey: H,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 14_000_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            AVVideoMaxKeyFrameIntervalKey: cfg.fps * 2
        ]
    ])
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

    var activeReaders: [String: ShotVideoReader] = [:]
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let renderStart = Date()

    func getShotFrame(_ s: CinemaFrameShot, t: Double) -> CIImage {
        let reader: ShotVideoReader
        if let r = activeReaders[s.id] { reader = r }
        else { let r = ShotVideoReader(shot: s); activeReaders[s.id] = r; reader = r }
        let dur = max(0.01, s.end - s.start)
        let u = clamp((t - s.start) / dur, 0.0, 1.0)
        let srcTime = s.in_sec + (t - s.start) * s.speed
        let raw = reader.frame(atSourceSec: srcTime) ?? CIImage(color: CIColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1)).cropped(to: outRect)
        return composeCinemaFrame(raw, shot: s, u: u, outW: outW, outH: outH, outRect: outRect, winRect: winRect)
    }

    for f in 0..<cfg.total_frames {
        autoreleasepool {
            let t = Double(f) / Double(cfg.fps)
            let active = cfg.shots.filter { t >= $0.start && t <= $0.end }
            let activeIds = Set(active.map { $0.id })
            for (k, r) in activeReaders where !activeIds.contains(k) {
                r.close(); activeReaders.removeValue(forKey: k)
            }

            var finalImg: CIImage
            var primaryShot: CinemaFrameShot? = active.last

            if active.isEmpty {
                let fb = cfg.shots.last!
                primaryShot = fb
                finalImg = getShotFrame(fb, t: fb.end)
            } else if active.count == 1 {
                finalImg = getShotFrame(active[0], t: t)
            } else {
                let prevShot = active[0]; let nextShot = active[1]
                let transDur = max(0.05, min(nextShot.trans_dur, prevShot.end - nextShot.start))
                let rawP = clamp((t - nextShot.start) / transDur, 0.0, 1.0)
                let p = smoothstep(rawP)
                primaryShot = p < 0.5 ? prevShot : nextShot
                let imgA = getShotFrame(prevShot, t: t)
                let imgB = getShotFrame(nextShot, t: t)
                finalImg = alphaMultiply(imgB, alpha: p).composited(over: imgA).cropped(to: outRect)
            }

            finalImg = frameOverlay.composited(over: finalImg).cropped(to: outRect)

            let inHookTitle = (t >= cfg.title_card.start && t <= cfg.title_card.end)
            let inClosing = (t >= cfg.closing_card.start)

            if inHookTitle {
                let finDur = max(0.05, cfg.title_card.fade_in_sec ?? 0.22)
                let fIn = easeOutCubic((t - cfg.title_card.start) / finDur)
                let fOut = easeOutCubic((cfg.title_card.end - t) / 0.65)
                finalImg = alphaMultiply(hookTitleImg, alpha: min(fIn, fOut)).composited(over: finalImg).cropped(to: outRect)
            } else if !inClosing, let s = primaryShot, let tag = s.film_tag, let hImg = headerImgs[tag] {
                let fIn = easeOutCubic((t - max(s.start, cfg.title_card.end)) / 0.55)
                let fOut = easeOutCubic((min(s.end, cfg.closing_card.start) - t) / 0.50)
                finalImg = alphaMultiply(hImg, alpha: clamp(min(fIn, fOut), 0, 1)).composited(over: finalImg).cropped(to: outRect)
            }

            if !inClosing {
                for (idx, q) in cfg.quotes.enumerated() {
                    if t >= q.start && t <= q.end {
                        let fIn = easeOutCubic((t - q.start) / 0.35)
                        let fOut = easeOutCubic((q.end - t) / 0.35)
                        let dy = (1.0 - fIn) * 10.0
                        finalImg = alphaMultiply(quoteImgs[idx].transformed(by: CGAffineTransform(translationX: 0, y: CGFloat(-dy))), alpha: min(fIn, fOut)).composited(over: finalImg).cropped(to: outRect)
                    }
                }
            }

            if inClosing {
                let a = easeOutCubic((t - cfg.closing_card.start) / 1.2)
                finalImg = alphaMultiply(closingOverlay, alpha: a).composited(over: finalImg).cropped(to: outRect)
            }

            while !writerInput.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.002) }
            var pxBuf: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, adaptor.pixelBufferPool!, &pxBuf)
            guard let pb = pxBuf else { fatalError("PixelBuffer alloc failed") }
            ciContext.render(finalImg, to: pb, bounds: outRect, colorSpace: colorSpace)
            adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(f), timescale: CMTimeScale(cfg.fps)))

            if f % 600 == 0 || f == cfg.total_frames - 1 {
                let elapsed = Date().timeIntervalSince(renderStart)
                print(String(format: "Rendered frame %4d / %d (%.1f%%) | %.1f fps | elapsed %.1fs",
                             f + 1, cfg.total_frames, Double(f + 1) / Double(cfg.total_frames) * 100.0, Double(f + 1) / max(0.01, elapsed), elapsed))
            }
        }
    }

    for (_, r) in activeReaders { r.close() }
    writerInput.markAsFinished()
    let sem = DispatchSemaphore(value: 0)
    writer.finishWriting { sem.signal() }
    sem.wait()
    if writer.status != .completed { fatalError("Writer failed: \(String(describing: writer.error))") }
    print("DONE! Total render time: \(String(format: "%.1f", Date().timeIntervalSince(t0)))s -> \(outVideo)")
}

let args = CommandLine.arguments
let outOverride = args.count >= 3 ? args[2] : nil
try runCinemaFrameRenderer(configPath: args[1], outVideoOverride: outOverride)
