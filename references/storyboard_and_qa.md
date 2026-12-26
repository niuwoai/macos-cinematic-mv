# Storyboard, Pacing & Troubleshooting Reference

## 0. Douyin / Short-Video Retention Architecture (2s / 5s / 15s Gates)

When publishing to Douyin, WeChat Channels, TikTok, or Reels, cold-feed viewers decide within **1.2–2.0 seconds** whether to swipe. Pair cinema aesthetics with high-retention pacing:

| Checkpoint | Algorithm Focus | Production Rule |
| --- | --- | --- |
| **0.0s – 2.0s** | 2s bounce rate (`2秒跳失率`) | Start on Frame 0 with high-motion / iconic-color imagery (never black fade-in or slow silent hold). Fire an iconic vocal/musical hook within `0.15s` and show the hook title within `0.25s` (`title_card.fade_in_sec: 0.22`). |
| **2.0s – 5.0s** | 5s retention (`5秒完播率`) | Cut across **2–3 bold color palettes** (`~1.6–2.0s` each) under one unbroken voice/music hook (`audio_group`) whose emotional punchline lands cleanly at `4.5s–8.0s`. |
| **5.0s – 15.0s** | 15s immersion | After the hook payoff, transition (`lightleak`) into a calmer, breathing shot so viewers relax into the story. |
| **30s / 75s / 135s** | Mid-roll drop-off prevention | Schedule an audiovisual pattern interrupt every ~30–45s (distinct color grade, music shift, or resonant vocal line). |
| **Final 5s** | Completion & comments | Hold a non-black hero frame with a subtle open-ended question (`closing_card.cta_line`, e.g., `"哪一帧画面曾击中过你？"`) to spark comments without breaking elegance. |

## 1. 3-Act Emotional Arc Template (3–4 min Song)

| Act | Song Section | Shot Length | Recommended Style | Color Grade | Transitions |
| --- | --- | --- | --- | --- | --- |
| **Act 0** | Intro (`0–16s`) | 5.5–7.5s | Opening hero `cinema` + soft `parallax` | `sunset_finale` → `warm_nostalgia` | `crossfade`, `blurfade` |
| **Act I** | Verse 1 (`16–48s`) | 5.5–6.5s | `parallax` + 1–2 `filmcard` for landscape photos | `warm_nostalgia` | `crossfade`, `blurfade` |
| **Act II** | Chorus 1 (`48–112s`) | 5.5–7.0s | Hero 2.5D `parallax` (with beat micro-breath) | `golden_radiant` | `lightleak` on downbeats, `zoomfade` |
| **Act III** | Guitar Solo / Bridge (`112–130s`) | 4.0–4.8s | Rhythmic `filmcard` instant-print montage | `film_memory` | `zoomfade`, `lightleak` |
| **Act IV** | Verse 2 (`130–163s`) | 6.0–6.5s | Intimate tight `cinema` close-ups + `filmcard` | `tender_mood` | `blurfade`, `crossfade` |
| **Act V** | Final Chorus + Outro (`163–228s`) | 6.0–9.0s | Soaring 2.5D `parallax` climax → bookend `cinema` outro | `golden_radiant` → `sunset_finale` | `lightleak`, `zoomfade`, `blurfade` |

## 2. Visual Style Selection Guide

- **`parallax`**: Best when Vision mask coverage is `0.15–0.85` and the subject is well-separated from background. Keep `parallax` between `0.036` and `0.048`—large enough to feel 3D/spatial, small enough to prevent background double-edge artifacts (background blur `sigma=10` melts edges cleanly).
- **`cinema`**: Best for wide atmospheric shots (sunsets, silhouettes), tight emotional close-ups (tears, eyes), or photos where background context shouldn't be blurred out.
- **`filmcard`**: Best for horizontal (`16:9` / `4:3`) photos in a vertical `9:16` MV, or rhythmic instrumental solo montages. Always preserves 100% of the landscape frame with zero awkward cropping.

## 3. Common macOS / Pipeline Issues & Fixes

| Symptom | Root Cause | Fix |
| --- | --- | --- |
| Widescreen movie clips look soft/blurry in 9:16 vertical MV | Trimming bottom subtitles + vertical crop shrinks source patch to ~300–480px wide, forcing 2.3×–4.0× digital upscale (worsened by `CIBloom`) | Always confirm layout with the user upfront; use `mv_cinema_frame_renderer.swift` (`1080×560` centered widescreen window over blurred color-matched backdrop + `CILanczosScaleTransform` + `CISharpenLuminance` + `CIUnsharpMask`, NO `CIBloom`) |
| Meta / prompt text leaks into video subtitles (e.g., `"7 部华语影史经典原声混剪"`, `"带原声"`) | Turning user requirements or asset counts into on-screen title subtitles | Follow requirements in execution only; keep all on-screen copy strictly poetic/diegetic (song title, mood line, film title + year, authentic quotes) |
| Editing-tool logo (`必剪`/`剪映`) or platform/TV watermark peeks into corner | Source clip carries corner watermark or TV bug not fully cropped | Run a 4-corner audit contact sheet across every shot before rendering; replace with clean source or crop via `trim_top` / `trim_bottom` / minimal edge zoom and re-verify |
| `swiftc: error opening /var/folders/.../ModuleCache` | Sandbox blocks default Clang/Swift module cache path | Pass `-module-cache-path /tmp/swift_mod_cache` (built into `build_tools.sh`) |
| `Failed to create CVPixelBufferPool` / `Metal device unavailable` | Apple Vision / Metal / VideoToolbox IOSurface needs GPU access outside sandbox | Keep `swiftc`, `sox`, `ffmpeg`, `python` sandboxed; run only the compiled Vision/Metal binaries with `BypassSandbox: true` |
| `sox WARN bass: clipped N samples` | Boosting EQ before headroom attenuation | Always put `gain -3` *before* `bass`/`treble` and `gain -n -1.5` *after* (built into `master_audio.sh`) |
| Landscape photo clips subject's face in 9:16 pan | `focal_x` near left/right edge + excessive `px0`/`px1` pan | Either anchor `focal_x_override` directly to the detected face with tiny pan (`<= 0.03`) in `parallax` mode, or use `filmcard` |
| Opening/closing text touches subject's head | Default `cy_ratio` lands on middle silhouette | Set `title_card.cy_ratio` / `closing_card.cy_ratio` (e.g. `0.72–0.76` for upper sky, `0.26–0.32` for open foreground) |
| Lyrics linger across instrumental guitar solo | Player OCR holds last line during instrumental break | Trim lyric `end` timestamp cleanly to the vocal end time before the solo begins |
| Final MP4 too large for WeChat (~400MB at 16 Mbps) | High-bitrate archival master | Export a mobile copy: `ffmpeg -i master.mp4 -c:v h264_videotoolbox -b:v 2500k -c:a copy mobile_wechat.mp4` |
