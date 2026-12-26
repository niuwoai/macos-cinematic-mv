# Changelog

## 1.2.2 - 2026-12-27

- Added **Douyin / Platform-Music Dialogue-Only Track Rule (Rule #14)**: when targeting Douyin / TikTok where the official song will be attached in-app, omit baked-in song BGM and mix only clean, smoothly faded original movie dialogue clips over silence, preserving exact song-duration sync so platform music and classic dialogue interweave naturally.

## 1.2.1 - 2026-12-27

- Added **Hard Source Resolution, Bitrate & Codec Gate (Rule #13)**: enforce `ffprobe` intake checks to hard-reject `< 720p` or `< 500 kbps` blurry sources (preferring `>= 1080p`, `>= 1.5 Mbps`, effective magnification `<= 1.35×`), pre-transcode `av1`/`vp9` clips to H.264 High on Apple M1/M2 to prevent silent black frames in `AVAssetReader`, and require 100% native `1080×1920` full-res key-frame sharpness QA before delivery.

## 1.2.0 - 2026-12-26

- Added **Widescreen Movie Clarity Gate (Rule #10)**: before rendering widescreen movie footage into 9:16 vertical MVs, proactively confirm with the user whether to use the recommended **9:16 Cinema-Frame Centered** layout (avoiding 2.3×–4.0× digital upscaling blur).
- Added **`scripts/mv_cinema_frame_renderer.swift`**: ultra-sharp Metal GPU cinema-frame renderer (`1080×560` centered widescreen window over color-matched blurred ambient theater backdrop, `CILanczosScaleTransform` + `CISharpenLuminance` + `CIUnsharpMask`, zero `CIBloom`, zero baked-in progress bar).
- Added **Zero Meta/Prompt Leakage on Screen (Rule #11)**: strictly forbid printing asset counts, synthesis/editing methods, or user prompt requirements (e.g., `"7 部...原声混剪"`, `"带原声"`, `"抖音高留存版"`) inside video frames; keep all on-screen text purely poetic and diegetic.
- Added **Zero Tool/Platform/Channel Logo Gate (Rule #12)**: strictly avoid editing-tool watermarks (`必剪`, `剪映`, `CapCut`), video-platform watermarks, and TV channel corner bugs via mandatory 4-corner pre-render audits, clean source replacement, or exact `trim_top`/`trim_bottom`/edge crop.

## 1.1.0 - 2026-12-26

- Added **Douyin / Short-Video Retention Architecture** (`2s` bounce gate, `5s` retention payoff, `15s` immersion settle, mid-roll pattern interrupts, and outro comment CTA) to `SKILL.md`, `references/storyboard_and_qa.md`, and README docs.
- Upgraded `mv_renderer.swift` with configurable `title_card.fade_in_sec` (enabling snappy `0.22s` Frame-0 hooks) and optional `closing_card.cta_line` for subtle comment-engagement prompts.

## 1.0.0 - 2026-12-24

- Initial public release of `macos-cinematic-mv`.
- Native Apple Vision face detection, saliency, and foreground subject cutout (`VNGenerateForegroundInstanceMaskRequest`) for 2.5D parallax depth.
- Native Apple Vision OCR lyric timestamp extractor for music-player screen recordings.
- Native Apple Accelerate (`vDSP`) 30fps FFT beat & energy tracker.
- Native Apple Metal + CoreImage + CoreText + VideoToolbox GPU MV renderer (~70 fps on Apple M2) supporting `parallax`, `cinema`, and `filmcard` styles, 5 color grades, 4 transitions, synchronized lyrics, and configurable title/closing cards (`cy_ratio`).
- Zero-clipping SoX + FFmpeg `-14 LUFS` audio mastering pipeline and Pillow QA contact-sheet verifier.
