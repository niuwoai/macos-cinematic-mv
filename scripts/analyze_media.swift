import Foundation
import AVFoundation
import Accelerate
import Vision
import CoreImage

// 1. Audio analysis using Accelerate vDSP -> 30fps energy/bass/onset JSON
func analyzeAudio(wavPath: String, outJsonPath: String, fps: Double = 30.0) throws {
    let url = URL(fileURLWithPath: wavPath)
    let file = try AVAudioFile(forReading: url)
    let format = file.processingFormat
    let sampleRate = format.sampleRate
    let totalSamples = Int(file.length)
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(totalSamples))!
    try file.read(into: buffer)
    guard let channelData = buffer.floatChannelData?[0] else {
        throw NSError(domain: "Audio", code: 1)
    }
    let samples = Array(UnsafeBufferPointer(start: channelData, count: Int(buffer.frameLength)))
    let duration = Double(samples.count) / sampleRate
    let totalFrames = Int(round(duration * fps))
    let hop = sampleRate / fps
    let fftSize = 1024
    let log2n = vDSP_Length(log2(Double(fftSize)))
    let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
    var window = [Float](repeating: 0, count: fftSize)
    vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))

    var rmsArr = [Float](repeating: 0, count: totalFrames)
    var bassArr = [Float](repeating: 0, count: totalFrames)
    var midArr = [Float](repeating: 0, count: totalFrames)
    var fluxArr = [Float](repeating: 0, count: totalFrames)
    var prevMag = [Float](repeating: 0, count: fftSize / 2)

    let binHz = Float(sampleRate) / Float(fftSize)
    let bassEnd = min(fftSize / 2 - 1, max(1, Int(220.0 / binHz)))
    let midStart = min(fftSize / 2 - 1, max(bassEnd + 1, Int(300.0 / binHz)))
    let midEnd = min(fftSize / 2 - 1, max(midStart + 1, Int(3200.0 / binHz)))

    for f in 0..<totalFrames {
        let center = Int(Double(f) * hop)
        let start = max(0, center - fftSize / 2)
        var frameBuf = [Float](repeating: 0, count: fftSize)
        let copyLen = min(fftSize, samples.count - start)
        if copyLen > 0 {
            for i in 0..<copyLen { frameBuf[i] = samples[start + i] }
        }
        var rms: Float = 0
        vDSP_rmsqv(frameBuf, 1, &rms, vDSP_Length(fftSize))
        rmsArr[f] = rms

        var windowed = [Float](repeating: 0, count: fftSize)
        vDSP_vmul(frameBuf, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))

        var realp = [Float](repeating: 0, count: fftSize / 2)
        var imagp = [Float](repeating: 0, count: fftSize / 2)
        var mag = [Float](repeating: 0, count: fftSize / 2)

        realp.withUnsafeMutableBufferPointer { rBuf in
            imagp.withUnsafeMutableBufferPointer { iBuf in
                var split = DSPSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                windowed.withUnsafeMutableBufferPointer { wBuf in
                    wBuf.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: fftSize / 2) { cPtr in
                        vDSP_ctoz(cPtr, 2, &split, 1, vDSP_Length(fftSize / 2))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &mag, 1, vDSP_Length(fftSize / 2))
            }
        }
        var count32 = Int32(fftSize / 2)
        vvsqrtf(&mag, mag, &count32)

        var bassSum: Float = 0
        for b in 1...bassEnd { bassSum += mag[b] }
        bassArr[f] = bassSum / Float(bassEnd)

        var midSum: Float = 0
        for b in midStart...midEnd { midSum += mag[b] }
        midArr[f] = midSum / Float(midEnd - midStart + 1)

        var flux: Float = 0
        for b in 1..<(fftSize / 2) {
            let diff = mag[b] - prevMag[b]
            if diff > 0 { flux += diff }
        }
        fluxArr[f] = flux
        prevMag = mag
    }
    vDSP_destroy_fftsetup(fftSetup)

    func normalize(_ arr: [Float]) -> [Double] {
        let sorted = arr.sorted()
        let p98 = sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.98))]
        let denom = max(p98, 1e-6)
        return arr.map { min(1.5, Double($0 / denom)) }
    }

    let nRms = normalize(rmsArr)
    let nBass = normalize(bassArr)
    let nMid = normalize(midArr)
    let nFlux = normalize(fluxArr)

    var beats: [Double] = []
    let minBeatGapFrames = Int(0.45 * fps)
    var lastBeat = -minBeatGapFrames
    for f in 2..<(totalFrames - 2) {
        let lo = max(0, f - 12)
        let hi = min(totalFrames, f + 12)
        let localAvg = (nFlux[lo..<hi].reduce(0, +)) / Double(hi - lo)
        if nFlux[f] > localAvg * 1.45 && nFlux[f] > 0.35 &&
           nFlux[f] >= nFlux[f-1] && nFlux[f] >= nFlux[f+1] &&
           (f - lastBeat) >= minBeatGapFrames {
            beats.append(Double(f) / fps)
            lastBeat = f
        }
    }

    var secSummary: [[String: Double]] = []
    let totalSecs = Int(ceil(duration))
    for s in 0..<totalSecs {
        let a = Int(Double(s) * fps)
        let b = min(totalFrames, Int(Double(s + 1) * fps))
        if a < b {
            let avgRms = nRms[a..<b].reduce(0, +) / Double(b - a)
            let avgBass = nBass[a..<b].reduce(0, +) / Double(b - a)
            secSummary.append(["sec": Double(s), "rms": (avgRms * 1000).rounded() / 1000, "bass": (avgBass * 1000).rounded() / 1000])
        }
    }

    let result: [String: Any] = [
        "duration": duration,
        "fps": fps,
        "total_frames": totalFrames,
        "beat_count": beats.count,
        "beats": beats.map { ($0 * 1000).rounded() / 1000 },
        "sec_summary": secSummary,
        "rms": nRms.map { ($0 * 1000).rounded() / 1000 },
        "bass": nBass.map { ($0 * 1000).rounded() / 1000 },
        "mid": nMid.map { ($0 * 1000).rounded() / 1000 }
    ]
    let data = try JSONSerialization.data(withJSONObject: result, options: [])
    try data.write(to: URL(fileURLWithPath: outJsonPath))
    print("Audio analyzed: duration=\(String(format: "%.3f", duration))s, frames=\(totalFrames), beats=\(beats.count)")
}

// 2. OCR lyrics from music-player screen recording via Apple Vision VNRecognizeTextRequest
func extractLyricsFromVideo(videoPath: String, startOffset: Double, duration: Double, outJsonPath: String, cropY: Double = 0.62, cropH: Double = 0.10) throws {
    let asset = AVURLAsset(url: URL(fileURLWithPath: videoPath))
    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.requestedTimeToleranceBefore = CMTime(seconds: 0.08, preferredTimescale: 600)
    generator.requestedTimeToleranceAfter = CMTime(seconds: 0.08, preferredTimescale: 600)

    let step = 0.25
    var rawTimeline: [(Double, String)] = []
    var t = 0.0
    while t <= duration {
        let vidTime = CMTime(seconds: startOffset + t, preferredTimescale: 600)
        if let cgImg = try? generator.copyCGImage(at: vidTime, actualTime: nil) {
            let w = cgImg.width
            let h = cgImg.height
            let cropRect = CGRect(x: Int(Double(w) * 0.04), y: Int(Double(h) * cropY), width: Int(Double(w) * 0.85), height: Int(Double(h) * cropH))
            if let cropped = cgImg.cropping(to: cropRect) {
                let req = VNRecognizeTextRequest()
                req.recognitionLanguages = ["zh-Hans", "en-US"]
                req.recognitionLevel = .accurate
                req.usesLanguageCorrection = true
                let handler = VNImageRequestHandler(cgImage: cropped, options: [:])
                try? handler.perform([req])
                let lines = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                let joined = lines.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
                rawTimeline.append((t, joined))
            }
        }
        t += step
    }

    var segments: [[String: Any]] = []
    var curText = ""
    var curStart = 0.0
    for (time, text) in rawTimeline {
        if text != curText {
            if !curText.isEmpty && (time - curStart) >= 0.4 {
                segments.append([
                    "start": (curStart * 100).rounded() / 100,
                    "end": (time * 100).rounded() / 100,
                    "text": curText
                ])
            }
            curText = text
            curStart = time
        }
    }
    if !curText.isEmpty {
        segments.append([
            "start": (curStart * 100).rounded() / 100,
            "end": (duration * 100).rounded() / 100,
            "text": curText
        ])
    }

    let data = try JSONSerialization.data(withJSONObject: segments, options: [.prettyPrinted])
    try data.write(to: URL(fileURLWithPath: outJsonPath))
    print("Extracted \(segments.count) lyric segments via Vision OCR -> \(outJsonPath)")
}

let args = CommandLine.arguments
if args.count >= 4 && args[1] == "audio" {
    try analyzeAudio(wavPath: args[2], outJsonPath: args[3])
} else if args.count >= 6 && args[1] == "lyrics" {
    let cropY = args.count >= 7 ? (Double(args[6]) ?? 0.62) : 0.62
    let cropH = args.count >= 8 ? (Double(args[7]) ?? 0.10) : 0.10
    try extractLyricsFromVideo(videoPath: args[2], startOffset: Double(args[3])!, duration: Double(args[4])!, outJsonPath: args[5], cropY: cropY, cropH: cropH)
} else {
    print("Usage: analyze_media audio <wav> <out.json> | lyrics <mp4> <offset> <dur> <out.json> [cropY] [cropH]")
}
