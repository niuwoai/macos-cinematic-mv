---
name: macos-cinematic-mv
description: >-
  Create cinema-grade vertical (9:16) or horizontal music videos (MVs) on Apple Silicon macOS
  from photos and audio/video sources using native Mac tools beyond FFmpeg: Apple Vision
  (face framing, foreground subject cutout for 2.5D parallax depth, screen-recording lyrics OCR),
  Accelerate vDSP (FFT beat/energy tracking), Metal + CoreImage + CoreText + VideoToolbox
  GPU rendering (~70fps), SoX audio mastering, Pillow QA contact sheets, and FFmpeg muxing.
  Use when the user asks to turn photos and a song/video audio into a polished MV, photo film,
  growth/memory reel, or cinematic lyric video on macOS.
---

# macOS Native Cinematic MV (`macos-cinematic-mv`)

Build movie-grade, beat-synced, 2.5D parallax music videos on Apple Silicon macOS by combining **Apple Vision + Metal/CoreImage + CoreText + VideoToolbox + Accelerate vDSP + SoX + Pillow + FFmpeg**—avoiding jittery CPU `zoompan` slideshows.

## Core Editorial & Quality Rules

1. **Never hold a static image too long**: Target **3.5s–7.5s per shot** (avg ~5.5s, synced to 4/8-bar musical phrases). With 10–30 photos over a 3–4 min song, design **30–45 shots** across a 3-act emotional arc so each photo appears 1–3 times with *different* framing/style (wide parallax, tight intimate cinema close-up, or 35mm Polaroid card).
2. **Never crop faces awkwardly**: Always run Apple Vision face detection first; anchor camera focal points to detected face centers and place faces in the upper-middle safe zone (`y ≈ 0.36–0.44` from top), cleanly above lower-third lyrics.
3. **Handle landscape photos gracefully in 9:16**: Never stretch or slap ugly black bars. Use either `filmcard` (floating 35mm instant print over dreamy blurred bokeh showing 100% of the landscape frame) or face-anchored `parallax`/`cinema` with conservative pan bounds.
4. **First and last frames must NEVER be pure black**: Frame 0 opens directly on a hero visual (soft luminance lift from ~75% → 100%); final frame lingers on a gently dimmed hero image with closing typography (`mean_luma > 15`).
5. **Typography must never collide with faces/silhouettes**: Place opening title & closing card cleanly in open sky/negative space; keep synchronized lyrics in the lower safe zone (`~76–86%` from top) over a whisper-soft bottom gradient scrim.
6. **Never bake a progress bar into the video**: Web and mobile video players already render their own playback progress bar. Do NOT draw any progress bar, scrubber hairline, or player chrome inside the MV frames—otherwise playback shows an ugly double progress bar.
7. **Zero-clipping smooth audio**: Always attenuate gain *before* SoX EQ (`gain -3` before `bass`/`treble`), apply a `2.0–2.2s` fade-out, then normalize with FFmpeg `loudnorm=I=-14:TP=-1.5`.
8. **Mandatory visual QA pass**: Always inspect both the **photo + Vision mask contact sheet** before rendering AND a **40-frame full-timeline overview + hero full-res spot-check frames** after rendering. Fix any framing/text collisions and re-render (takes ~90s on M2 Metal).
9. **Short-video / Douyin retention gates (2s / 5s / 15s / Mid-roll / Comment CTA)**: When targeting Douyin, Channels, Reels, or TikTok feeds, NEVER open on a slow silent static shot:
   - **0.0s–2.0s (2s bounce gate)**: Open directly on high-motion / iconic-color visual impact + an immediate audio/vocal hook within `0.15s` + snappy `0.2s–0.3s` hook title (`title_card.fade_in_sec: 0.22`).
   - **2.0s–5.0s (5s retention gate)**: Deliver **2–3 bold color-palette cuts** inside the first 5 seconds while an unbroken iconic vocal/lyric hook (`audio_group`) lands its emotional punchline around `4.5s–8.0s`.
   - **5.0s–15.0s (15s immersion settle)**: Transition via `lightleak` into a quieter, breathing scene so viewers shift from hook-attention into deep emotional immersion.
   - **Mid-roll (every 30–45s)**: Insert audiovisual pattern interrupts (palette/tempo/vocal shifts) to prevent mid-video drop-off.
   - **Outro (last 5s)**: Add a subtle, tasteful open-ended reflection prompt (`closing_card.cta_line`) over the non-black closing frame to boost comments and replays.
10. **Widescreen movie clips in 9:16 vertical MVs — ALWAYS confirm layout with the user BEFORE rendering to prevent upscaling blur**:
    - Cropping a `16:9` or `2.35:1` movie clip (especially after trimming ~14–16% burned-in bottom subtitles) and zooming it up to fill `1080×1920` forces a **2.3×–4.0× digital upscale**, making faces and textures noticeably soft/blurry (compounded further if `CIBloom` is enabled).
    - **Mandatory Pre-Render Clarification**: Whenever a vertical `9:16` MV incorporates widescreen movie/video footage, proactively explain this trade-off and ask the user to choose *before* rendering:
      - **(Recommended for maximum sharpness) 9:16 Widescreen Cinema-Frame Centered (`scripts/mv_cinema_frame_renderer.swift`)**: Displays the original widescreen film at full width (`1080×560` centered window) over a color-matched blurred ambient theater backdrop (`sigma=42`), scaled with **`CILanczosScaleTransform`** + **`CISharpenLuminance` + `CIUnsharpMask`** (and **NO `CIBloom`**). Native framing stays intact with Blu-ray-like clarity, while dedicated top/bottom negative-space zones hold the title, film plaque, and subtitles cleanly without colliding with faces.
      - **Fullscreen 9:16 vertical crop**: Only use when the user explicitly prefers edge-to-edge vertical fill after being informed of the upscaling softness trade-off (or when using native 4K / vertical sources).
11. **NEVER leak production mechanics, asset counts, or user prompt instructions onto on-screen text**:
    - Follow every user requirement in execution (e.g., original movie audio, pure Chinese classics, 7 films, 22 photos, Douyin retention hooks, AI synthesis), but **NEVER write those meta-details into video titles, subtitles, film plaques, or closing cards**.
    - **Forbidden examples on screen**: `"7 部华语影史经典原声混剪"`, `"原声混剪"`, `"带电影原声"`, `"22 张照片生成"`, `"抖音高留存版"`, `"4K 精修混剪"`.
    - **Allowed on screen**: Strictly diegetic, poetic, and editorial copy only — song title, pure mood/theme subtitle (e.g. `"世事本无常"`), film title + year (`《霸王别姬》 1993`), authentic lyrics/dialogue quotes, or a quiet closing reflection question.
12. **Zero editing-tool logos, video-platform watermarks, or TV channel badges**:
    - Never allow any third-party tool logo (`必剪`, `剪映`, `CapCut`, `快剪辑`, etc.), video-site watermark (`Bilibili`, `抖音`, `西瓜视频`, `1905`, `爱奇艺`, `腾讯视频`, `优酷`, etc.), or TV station corner bug to survive in any rendered frame.
    - Before rendering, inspect a **4-corner audit contact sheet** covering every source clip. Prefer clean/unwatermarked sources first; if a corner logo exists on an otherwise irreplaceable classic scene, cleanly crop it out via `trim_top` / `trim_bottom` / minimal edge zoom (or replace the clip) and re-verify in post-render QA.
13. **Hard source resolution, bitrate & codec gate (`ffprobe` mandatory — NEVER ship blurry low-res MVs)**:
    - **Reject low-res / low-bitrate clips before timeline build**: Always run `ffprobe` on every downloaded video clip. Prefer `>= 1080p` (`width >= 1920` or `height >= 1080`) with `>= 1.5 Mbps`; **hard-reject any clip with `height < 720` (e.g. 404p / 480p / 576p low-res) or heavily compressed live-action `< 500 kbps`**, and re-search/replace rather than letting blurry footage enter the timeline. Keep effective magnification `<= 1.35×`.
    - **Check Apple Silicon codec compatibility (`av1` / `vp9`)**: On Apple M1/M2 where hardware AV1 decode is absent in `AVAssetReader`, pre-transcode any `av1`/`vp9` source clips to `H.264 High yuv420p` (`ffmpeg -c:v libx264 -crf 18 -pix_fmt yuv420p`) before rendering so no shot ever decodes as a black frame.
    - **Full-resolution sharpness QA**: During Step 6 QA, always inspect at least 3 **100% native `1080×1920` spot-check frames** (not just downscaled overview grids) to verify crisp facial/texture detail and zero upscaling haze before delivery.
14. **Douyin / TikTok platform-music audio mode (no baked-in song BGM + selective movie dialogue track)**:
    - When producing an MV intended for Douyin / TikTok / Channels where the creator will attach the official song from the platform's music library (e.g., exact 4:33 official soundtrack), **do NOT bake the background song into the exported MP4 audio track** (keep the video duration and lyric/cut timing synced to the exact official song length!).
    - Instead, author a **clean dialogue-only audio track**: keep silence (`anullsrc`) across music-only sections and weave in **3–5 iconic, uncut original movie dialogue moments** aligned with their visual scenes (smooth `0.35s` fade-in / `0.6s` fade-out, rejecting any clip that has clashing BGM underneath). When the creator selects the official track in Douyin, the platform music and original film dialogue blend seamlessly for maximum emotional nostalgia.

---

## Reusable Toolkit (`scripts/`)

All source scripts live inside this skill's `scripts/` folder:

- [build_tools.sh](./scripts/build_tools.sh) — Compiles the three Swift binaries with `-O` and sandbox-safe module cache (`/tmp/swift_mod_cache`).
- [master_audio.sh](./scripts/master_audio.sh) — Extracts an exact time slice (e.g., last 3m48s of a video) and masters it via SoX + FFmpeg (`-14 LUFS`, `-1.5 dB` peak, zero clipping) + exports 22.05kHz mono WAV for FFT analysis.
- [analyze_media.swift](./scripts/analyze_media.swift) —
  - `audio`: Apple `Accelerate` (`vDSP`) 30fps RMS / bass / mid / spectral-flux beat analyzer → `audio_features.json`.
  - `lyrics`: Apple `Vision` (`VNRecognizeTextRequest`) OCR scanner for extracting exact synchronized lyric timestamps from music-player screen recordings → `lyrics_ocr.json`.
- [analyze_photos.swift](./scripts/analyze_photos.swift) — Apple `Vision` face detection (`VNDetectFaceRectanglesRequest`), saliency, and Neural Engine foreground subject cutout (`VNGenerateForegroundInstanceMaskRequest`, macOS 14+) → `photo_analysis.json` + `masks/*_mask.png`.
- [mv_renderer.swift](./scripts/mv_renderer.swift) — Native Apple `Metal` + `CoreImage` + `CoreText` + `AVAssetWriter` (`VideoToolbox` H.264 16 Mbps) GPU renderer supporting:
  - 3 shot styles: `parallax` (true 2.5D Vision foreground cutout over bokeh background with golden dust particles drifting *between* layers), `cinema` (sub-pixel float Ken Burns/pan), `filmcard` (floating 35mm instant print with editorial caption over bokeh backdrop).
  - 5 cohesive film grades: `warm_nostalgia`, `golden_radiant`, `film_memory`, `tender_mood`, `sunset_finale`.
  - 4 smooth transitions: `crossfade`, `lightleak`, `blurfade`, `zoomfade`.
  - Beat-reactive micro-breath on chorus peaks, Retina Chinese CoreText lyrics (`Songti SC` / `PingFang SC`), and title/closing cards (no baked-in progress bar, keeping the bottom frame clean for native web/mobile player controls).
- [mv_cinema_frame_renderer.swift](./scripts/mv_cinema_frame_renderer.swift) — Ultra-sharp **9:16 Widescreen Cinema-Frame Centered** Metal GPU renderer built specifically for widescreen movie clips in vertical MVs: renders a full-width `1080×560` cinema window over a color-matched blurred theater backdrop using `CILanczosScaleTransform` + `CISharpenLuminance` + `CIUnsharpMask` (zero 3× digital zoom, zero `CIBloom`, zero baked-in progress bar), with dedicated upper film-title and lower subtitle zones.
- [make_qa_sheets.py](./scripts/make_qa_sheets.py) — Generates EXIF-transposed previews, photo+mask verification grid, and post-render 40-frame QA overview + first/last frame luminance check.

See [timeline_example.json](./examples/timeline_example.json) for the exact timeline schema and [storyboard_and_qa.md](./references/storyboard_and_qa.md) for pacing, color-grade, and troubleshooting guidelines.

---

## Standard 6-Step Workflow

### Step 1: Inspect Assets & Build Native Tools

1. List all images and audio/video files; probe video duration with `ffprobe` to compute exact audio slice start/duration (e.g., last 3m48s = `duration - 228.0`).
2. Compile the Swift binaries into `<work>/bin/`:
   ```bash
   bash <skill_dir>/scripts/build_tools.sh <skill_dir>/scripts <work>/bin
   ```
   *(Compiles cleanly inside sandbox via `-module-cache-path /tmp/swift_mod_cache`.)*

### Step 2: Master Audio & Analyze Beats / Lyrics

1. Extract and master the audio track (replace `<offset>` and `<dur>`):
   ```bash
   bash <skill_dir>/scripts/master_audio.sh <source_media> <offset_sec> <duration_sec> <work>
   ```
   Verify output shows zero SoX clipping warnings and `max_volume <= -1.5 dB`.
2. Run FFT beat/energy analysis (runs inside sandbox):
   ```bash
   <work>/bin/analyze_media audio <work>/audio_mono.wav <work>/audio_features.json
   ```
3. Listen to `<work>/audio_master.m4a` directly to map musical sections (Intro, Verse, Chorus, Solo/Bridge, Final Chorus, Outro).
4. If the source video is a music player screen recording with visible lyrics, extract exact lyric timestamps via Apple Vision OCR *(requires GPU/IOSurface access outside sandbox)*:
   ```bash
   <work>/bin/analyze_media lyrics <source_video> <offset_sec> <duration_sec> <work>/lyrics_ocr.json
   ```
   Clean/merge noisy OCR repeats into canonical lines and fade out lyrics cleanly during instrumental solos.

### Step 3: Vision Face Framing & 2.5D Depth Segmentation

1. Run Apple Vision analysis on the source photo folder *(requires GPU/IOSurface access outside sandbox)*:
   ```bash
   <work>/bin/analyze_photos <photos_dir> <work>/masks <work>/photo_analysis.json
   ```
2. Generate EXIF-corrected previews and the side-by-side **Photo + Vision Mask QA Sheet**:
   ```bash
   python3 <skill_dir>/scripts/make_qa_sheets.py prep <photos_dir> <work>
   ```
3. **Visually inspect** `<work>/all_photos_and_masks.jpg` and individual previews so you understand every photo's mood, lighting, aspect ratio, and mask quality before designing the storyboard.

### Step 4: Author 3-Act Storyboard (`mv_timeline.json`)

Write a Python generator (or edit JSON directly following [timeline_example.json](./examples/timeline_example.json)) that:
- Maps all photos into a **3-act emotional arc** matched to the song structure (Intro → Verse 1 → Chorus 1 → Solo/Bridge `filmcard` montage → Tender Verse 2 → Climax Chorus 2 → Bookend Outro).
- Validates:
  - All intended photos are used;
  - Zero timeline gaps (`shots[i].end > shots[i+1].start`) and zero 3-way overlaps;
  - `total_frames == round(duration * fps)`.

### Step 5: Render on Apple Metal GPU & Mux

1. Run the Metal GPU renderer *(requires Metal/VideoToolbox access outside sandbox)*:
   ```bash
   <work>/bin/mv_renderer <work>/mv_timeline.json
   ```
   Runs at ~65–80 fps on Apple M2 (~90s for a 3m48s 1080×1920 30fps MV).
2. Mux video + mastered audio with FFmpeg (`+faststart`):
   ```bash
   ffmpeg -y -hide_banner -loglevel warning \
     -i <work>/mv_video_only.mp4 -i <work>/audio_master.m4a \
     -map 0:v:0 -map 1:a:0 -c:v copy -c:a copy -movflags +faststart -t <duration_sec> <output.mp4>
   ```

### Step 6: Mandatory Verification & Visual QA Loop

1. Run full decode verification, stream probe, luminance check, and 40-frame QA sheet extraction:
   ```bash
   ffmpeg -hide_banner -loglevel error -i <output.mp4> -f null - && echo "FULL_DECODE_OK"
   python3 <skill_dir>/scripts/make_qa_sheets.py qa <output.mp4> <work>/qa <duration_sec>
   ```
2. **Visually inspect** `<work>/qa/qa_overview.jpg` plus key full-res spot-check frames (opening title, parallax hero, filmcard, wide landscape pan, climax, closing card).
3. Check for:
   - Clipped faces near edges (adjust `focal_x_override` / `px0..px1` or switch to `parallax`/`filmcard`);
   - Title/closing text overlapping subject heads (adjust `cy` in `renderTitleCard` / `renderClosingCard`);
   - First/last frame non-black (`mean_luma > 15`).
4. Save a clean high-res cover JPG from the opening hero frame (e.g., `t=3.5s`). If the user needs a lightweight WeChat/mobile share version (~50MB), transcode with `-c:v h264_videotoolbox -b:v 2200k` or `-c:v libx264 -crf 24`.
