# macos-cinematic-mv

[简体中文](./README.zh-CN.md) | English

An Agent Skill (`SKILL.md` + native macOS Swift/Metal/Vision toolkit) for turning photos and music/video audio into **cinema-grade vertical (9:16) or horizontal music videos (MVs)** on Apple Silicon macOS—going far beyond jittery FFmpeg `zoompan` slideshows.

## Why Native macOS Tools?

Instead of relying solely on CPU-bound FFmpeg filters, `macos-cinematic-mv` unlocks the full Apple Silicon media stack directly via compiled Swift binaries alongside SoX, Pillow, and FFmpeg:

- **Apple Vision Neural Engine (`VNDetectFaceRectanglesRequest` + `VNGenerateForegroundInstanceMaskRequest`)**
  - Automatic face-safe focal framing so subjects are never awkwardly cropped.
  - Studio-grade foreground subject cutouts for **true 2.5D depth parallax** (sharp subject moving over creamy optical bokeh background with golden dust particles drifting *between* foreground and background).
- **Apple Vision Lyrics OCR (`VNRecognizeTextRequest`)**
  - Extracts frame-accurate synchronized lyric timestamps straight from music-player screen recordings.
- **Apple Accelerate (`vDSP`) FFT Audio Analysis**
  - 30fps RMS energy, bass kick envelope, and beat/onset peak tracking to drive organic chorus micro-breath and beat-synced cuts.
- **Apple Metal + CoreImage + CoreText + VideoToolbox GPU Renderer (~70 fps on M2)**
  - Sub-pixel float-precision camera motion (zero integer jitter).
  - **3 shot styles**: `parallax` (2.5D depth), `cinema` (smooth optical pan/zoom), and `filmcard` (floating 35mm instant print with editorial caption over blurred bokeh—ideal for horizontal photos in 9:16 and instrumental solos).
  - **5 cohesive film color grades**: `warm_nostalgia`, `golden_radiant`, `film_memory`, `tender_mood`, `sunset_finale`.
  - **4 smooth transitions**: `crossfade`, `lightleak` (warm anamorphic flare), `blurfade` (optical lens defocus), `zoomfade`.
  - Retina anti-aliased Chinese/English CoreText lyrics and title/closing cards (no baked-in progress bar, avoiding duplicate progress bars in web and mobile players).
  - Renders a full **3m48s 1080×1920 @ 30fps (6,840 frames)** 16 Mbps H.264 master in **~90 seconds** on Apple M2.
- **SoX + FFmpeg Audio Mastering & Pillow Visual QA**
  - Zero-clipping SoX EQ & smooth cosine fade-out + `-14 LUFS / -1.5 dB TP` loudness normalization.
  - Mandatory pre-render photo+mask contact sheet and post-render 40-frame full-timeline QA audit + non-black first/last frame luminance verification.
- **Douyin / Short-Video Retention Architecture (v1.1.0)**
  - Built-in **2s bounce gate**, **5s retention payoff** (2–3 bold palette cuts under an unbroken vocal/music hook with `0.22s` snappy Frame-0 title), **15s immersion settle**, mid-roll pattern interrupts, and subtle outro comment CTA (`cta_line`).
- **Ultra-Sharp 9:16 Cinema-Frame Movie Mode & Clean Editorial Copy (v1.2.0)**
  - Dedicated `mv_cinema_frame_renderer.swift` preserves original widescreen movie framing and Blu-ray sharpness (`1080×560` centered cinema window + `CILanczosScaleTransform` + `CISharpenLuminance` + `CIUnsharpMask`, zero 3× upscaling blur, zero hazy bloom) — with mandatory user confirmation before cropping widescreen footage into 9:16.
  - Strict zero-meta-leakage & zero-logo rules: never print clip counts, editing/synthesis methods, or prompt requirements on screen, and audit all 4 corners to eliminate any tool (`必剪`/`剪映`/`CapCut`), video-platform, or TV channel watermarks.
- **Hard Source Resolution, Bitrate & Codec Gate (v1.2.1)**
  - Mandatory `ffprobe` intake gate rejects `< 720p` or `< 500 kbps` blurry sources (preferring `>= 1080p`, `>= 1.5 Mbps`, effective magnification `<= 1.35×`), automatically flags `av1`/`vp9` clips for H.264 pre-transcoding on M1/M2 Macs, and requires 100% native `1080×1920` key-frame sharpness QA before delivery.
- **Douyin Native-Music Dialogue-Only Track Mode (v1.2.2)**
  - For Douyin / TikTok uploads where the official song is added inside the app, exports a **no-BGM, dialogue-only audio track** (clean silence + smoothly faded iconic original movie dialogue clips aligned to exact visual timestamps), letting platform music and original cinema lines interweave naturally.

## Requirements

- **macOS 14+** on Apple Silicon (M1 / M2 / M3 / M4) with Xcode Command Line Tools (`swiftc`)
- **FFmpeg** & **SoX**: `brew install ffmpeg sox`
- **Python 3** with **Pillow**: `pip install Pillow`

## Installation as an Agent Skill

### Option 1: Install via `skills` CLI
```bash
npx skills add niuwoai/macos-cinematic-mv
```

### Option 2: Antigravity / Claude Code / Codex Local Install
```bash
# Global Antigravity skills directory
git clone https://github.com/niuwoai/macos-cinematic-mv.git ~/.gemini/config/skills/macos-cinematic-mv

# Or workspace-level .agents/skills/
git clone https://github.com/niuwoai/macos-cinematic-mv.git .agents/skills/macos-cinematic-mv
```

## Quick Start (Standalone CLI)

```bash
# 1. Compile the 3 native Swift tools
bash scripts/build_tools.sh scripts ./work/bin

# 2. Extract & master audio (e.g., last 228s starting at 12.68s)
bash scripts/master_audio.sh ./source/song_video.mp4 12.683 228.0 ./work

# 3. Analyze beats & (optional) extract lyrics from screen recording
./work/bin/analyze_media audio ./work/audio_mono.wav ./work/audio_features.json
./work/bin/analyze_media lyrics ./source/song_video.mp4 12.683 228.0 ./work/lyrics_ocr.json

# 4. Run Apple Vision face detection & foreground 2.5D depth cutouts
./work/bin/analyze_photos ./source ./work/masks ./work/photo_analysis.json
python3 scripts/make_qa_sheets.py prep ./source ./work

# 5. Author ./work/mv_timeline.json (see examples/timeline_example.json) and render on Metal GPU
./work/bin/mv_renderer ./work/mv_timeline.json

# 6. Mux final MV & generate 40-frame QA overview
ffmpeg -y -i ./work/mv_video_only.mp4 -i ./work/audio_master.m4a \
  -map 0:v:0 -map 1:a:0 -c:v copy -c:a copy -movflags +faststart -t 228.0 ./final_mv.mp4
python3 scripts/make_qa_sheets.py qa ./final_mv.mp4 ./work/qa 228.0
```

## Repository Structure

```text
macos-cinematic-mv/
├── SKILL.md                        # Agent skill instructions & 6-step runbook
├── README.md / README.zh-CN.md     # Documentation
├── scripts/
│   ├── build_tools.sh              # One-command swiftc -O builder
│   ├── master_audio.sh             # Zero-clipping SoX + FFmpeg -14 LUFS mastering
│   ├── analyze_media.swift         # Accelerate vDSP beat tracker + Vision lyrics OCR
│   ├── analyze_photos.swift        # Vision face framing + foreground depth masks
│   ├── mv_renderer.swift           # Metal + CoreImage + CoreText + VideoToolbox GPU renderer
│   ├── mv_cinema_frame_renderer.swift # Ultra-sharp 9:16 centered widescreen cinema-frame GPU renderer
│   └── make_qa_sheets.py           # Pre-render mask grid & post-render 40-frame QA audit
├── examples/
│   └── timeline_example.json       # Annotated storyboard timeline schema
└── references/
    └── storyboard_and_qa.md        # 3-act pacing guide & macOS troubleshooting
```

## License

[MIT](./LICENSE)
