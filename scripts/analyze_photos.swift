import Foundation
import Vision
import CoreImage
import ImageIO
import UniformTypeIdentifiers

let ciContext = CIContext(options: [.useSoftwareRenderer: false])

func loadOrientedCIImage(path: String) -> CIImage? {
    let url = URL(fileURLWithPath: path)
    return CIImage(contentsOf: url, options: [.applyOrientationProperty: true])
}

func saveGrayPNG(_ ciImg: CIImage, to path: String) throws {
    let extent = ciImg.extent
    let cs = CGColorSpaceCreateDeviceGray()
    guard let cgImg = ciContext.createCGImage(ciImg, from: extent, format: .L8, colorSpace: cs) else {
        throw NSError(domain: "Image", code: 4)
    }
    let url = URL(fileURLWithPath: path)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "Image", code: 5)
    }
    CGImageDestinationAddImage(dest, cgImg, nil)
    CGImageDestinationFinalize(dest)
}

func analyzePhotos(srcDir: String, outDir: String, outJson: String) throws {
    try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
    let files = try FileManager.default.contentsOfDirectory(atPath: srcDir)
        .filter {
            let l = $0.lowercased()
            return l.hasSuffix(".jpg") || l.hasSuffix(".png") || l.hasSuffix(".jpeg") || l.hasSuffix(".heic") || l.hasSuffix(".webp")
        }
        .sorted()

    var results: [[String: Any]] = []

    for f in files {
        let fullPath = (srcDir as NSString).appendingPathComponent(f)
        let baseName = (f as NSString).deletingPathExtension
        guard let ciImg = loadOrientedCIImage(path: fullPath) else {
            print("Failed to load \(f)")
            continue
        }
        let extent = ciImg.extent
        let w = Double(extent.width)
        let h = Double(extent.height)
        let img = ciImg.transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))

        let handler = VNImageRequestHandler(ciImage: img, options: [:])
        let faceReq = VNDetectFaceRectanglesRequest()
        let salReq = VNGenerateAttentionBasedSaliencyImageRequest()
        try handler.perform([faceReq, salReq])

        var faces: [[String: Double]] = []
        for obs in (faceReq.results ?? []) {
            let b = obs.boundingBox
            let cx = Double(b.midX)
            let cyTop = 1.0 - Double(b.midY)
            faces.append([
                "x": Double(b.origin.x),
                "y_top": 1.0 - Double(b.origin.y + b.height),
                "w": Double(b.width),
                "h": Double(b.height),
                "cx": cx,
                "cy_top": cyTop
            ])
        }

        var salCenter = [0.5, 0.45]
        if let salObs = salReq.results?.first, let objs = salObs.salientObjects, let primary = objs.first {
            let b = primary.boundingBox
            salCenter = [Double(b.midX), 1.0 - Double(b.midY)]
        }

        var maskOk = false
        var maskCoverage = 0.0
        if #available(macOS 14.0, *) {
            let maxDim = max(w, h)
            let scale = min(1.0, 1600.0 / maxDim)
            let scaledImg = img.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let maskHandler = VNImageRequestHandler(ciImage: scaledImg, options: [:])
            let maskReq = VNGenerateForegroundInstanceMaskRequest()
            do {
                try maskHandler.perform([maskReq])
                if let obs = maskReq.results?.first, !obs.allInstances.isEmpty {
                    let maskBuf = try obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: maskHandler)
                    let maskCI = CIImage(cvPixelBuffer: maskBuf)
                    let avgFilter = CIFilter(name: "CIAreaAverage", parameters: [
                        kCIInputImageKey: maskCI,
                        kCIInputExtentKey: CIVector(cgRect: maskCI.extent)
                    ])!
                    if let avgOut = avgFilter.outputImage {
                        var px = [UInt8](repeating: 0, count: 4)
                        ciContext.render(avgOut, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
                        maskCoverage = Double(px[0]) / 255.0
                    }
                    let maskPath = (outDir as NSString).appendingPathComponent("\(baseName)_mask.png")
                    try saveGrayPNG(maskCI, to: maskPath)
                    maskOk = true
                }
            } catch {
                print("Mask failed for \(f): \(error)")
            }
        }

        let primaryFace = faces.max(by: { ($0["w"]! * $0["h"]!) < ($1["w"]! * $1["h"]!) })
        let fx = primaryFace?["cx"] ?? salCenter[0]
        let fy = primaryFace?["cy_top"] ?? salCenter[1]

        results.append([
            "file": f,
            "base": baseName,
            "width": Int(w),
            "height": Int(h),
            "aspect": (w / h * 1000).rounded() / 1000,
            "faces": faces,
            "saliency": salCenter,
            "focal_x": (fx * 1000).rounded() / 1000,
            "focal_y": (fy * 1000).rounded() / 1000,
            "mask_ok": maskOk,
            "mask_coverage": (maskCoverage * 1000).rounded() / 1000
        ])
        print(String(format: "%@ (%dx%d) faces=%d focal=(%.2f,%.2f) mask=%@ cov=%.2f",
                     f, Int(w), Int(h), faces.count, fx, fy, maskOk ? "YES" : "NO", maskCoverage))
    }

    let data = try JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted])
    try data.write(to: URL(fileURLWithPath: outJson))
}

let args = CommandLine.arguments
if args.count < 4 {
    print("Usage: analyze_photos <photos_dir> <masks_out_dir> <out.json>")
    exit(1)
}
try analyzePhotos(srcDir: args[1], outDir: args[2], outJson: args[3])
