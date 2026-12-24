# Changelog

## 1.0.0 - 2026-12-24

- Initial public release of `macos-cinematic-mv`.
- Native Apple Vision face detection, saliency, and foreground subject cutout (`VNGenerateForegroundInstanceMaskRequest`) for 2.5D parallax depth.
- Native Apple Vision OCR lyric timestamp extractor for music-player screen recordings.
- Native Apple Accelerate (`vDSP`) 30fps FFT beat & energy tracker.
- Native Apple Metal + CoreImage + CoreText + VideoToolbox GPU MV renderer (~70 fps on Apple M2) supporting `parallax`, `cinema`, and `filmcard` styles, 5 color grades, 4 transitions, synchronized lyrics, and configurable title/closing cards (`cy_ratio`).
- Zero-clipping SoX + FFmpeg `-14 LUFS` audio mastering pipeline and Pillow QA contact-sheet verifier.
