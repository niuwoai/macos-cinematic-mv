# macos-cinematic-mv

简体中文 | [English](./README.md)

一套专为 Apple Silicon macOS 打造的电影感 MV 制作 Agent Skill（`SKILL.md` + 原生 Swift/Metal/Vision 工具链）。超越传统 FFmpeg `zoompan` 卡顿幻灯片，把照片素材与歌曲/录屏音频打造成 **影院级 9:16 竖屏或横屏 2.5D 视差音乐短片**。

## 核心能力（不止 FFmpeg）

直接调用 Apple Silicon 原生 GPU 与神经引擎框架，配合 SoX、Pillow、FFmpeg 协同完成全流程：

- **Apple Vision 神经引擎（人脸定位 + 2.5D 前景主体抠图）**
  - `VNDetectFaceRectanglesRequest` 自动锚定人脸焦点，构图始终位于安全黄金区，告别“切脸”。
  - `VNGenerateForegroundInstanceMaskRequest` 自动抠出清晰人物前景，与光学虚化背景分速运动，并在**前景与背景之间**穿插暖金色微尘光斑，实现真正立体的 **2.5D 空间景深视差**。
- **Apple Vision 录屏歌词 OCR（`VNRecognizeTextRequest`）**
  - 直接从音乐播放器录屏视频中按帧扫描提取精准歌词时间码，同步误差小于 0.25s。
- **Apple Accelerate (`vDSP`) FFT 音频节拍分析**
  - 提取 30fps 逐帧响度、低频鼓点包络与节拍点，驱动副歌微呼吸推镜与节拍卡点转场。
- **Apple Metal + CoreImage + CoreText + VideoToolbox GPU 渲染引擎（M2 实测 ~70 fps）**
  - 亚像素浮点精度运镜，彻底消除 CPU `zoompan` 锯齿与抖动。
  - **3 种镜头样式**：`parallax`（2.5D 景深视差）、`cinema`（平滑光学推拉摇）、`filmcard`（35mm 宝丽来胶片卡片悬浮于梦幻虚化背景，优雅解决 9:16 竖屏里的横图展示与间奏蒙太奇）。
  - **5 套电影感调色**：`warm_nostalgia`、`golden_radiant`、`film_memory`、`tender_mood`、`sunset_finale`。
  - **4 种自然转场**：`crossfade`、`lightleak`（暖金胶片漏光）、`blurfade`（光学散焦溶变）、`zoomfade`。
  - 高清 Retina 中文字体渲染（宋体 / 苹方同步歌词与片头/片尾卡片；不内置冗余进度条，避免与网络/移动端播放器自带进度条重叠）。
  - 实测在 Apple M2 上渲染 **3 分 48 秒 1080×1920 @ 30fps（6840 帧）** 16Mbps 高码率母版仅需 **约 90 秒**。
- **SoX 零削波母带 + Pillow 全片视觉 QA 闭环**
  - 先降增益再微调 EQ 的零削波 SoX 处理 + 2.2s 平滑淡出 + FFmpeg `-14 LUFS / -1.5 dB` 响度标准化。
  - 渲染前必看「照片+遮罩对照质检表」，渲染后必做「40 格全时间轴巡检 + 首尾帧非黑场亮度检测 + 关键帧高清复核」。
- **抖音 / 短视频高留存结构规范（v1.1.0）**
  - 内置 **2 秒跳失线**（第 0 帧高光画面 + 0.15s 人声钩子 + `0.22s` 快入标题）、**5 秒留存线**（前 5 秒 2–3 组撞色高光切镜 + 不断轨金句收束）、**15 秒入戏过渡**、中段防滑走节奏锚点，以及尾帧轻互动问句（`cta_line`）。
- **宽屏电影超清居中画幅模式与纯净文案规范（v1.2.0）**
  - 新增 `mv_cinema_frame_renderer.swift`：针对引入宽屏电影片段的 9:16 竖屏 MV，渲染前先向用户确认画幅方案，推荐使用「`1080×560` 原生宽画幅居中 + 同色系模糊氛围影院底 + Lanczos + 双重精锐化（无模糊 Bloom）」，彻底告别 2.3×–4.0× 竖屏裁切放大发虚。
  - 严禁把素材数量、制作方式、原声/混剪等提示词要求写进视频画面文案；严禁在成片任何角落出现剪辑工具 Logo（必剪、剪映等）、视频网站水印或电视台台标（渲染前必做全分镜四角巡检，优先替换无标源或精确裁切剔除）。
- **源素材分辨率 / 码率 / 编码硬门槛（v1.2.1）**
  - 入库前强制 `ffprobe` 校验：优先 `>= 1080p`（`>= 1.5 Mbps`），硬拒绝 `< 720p` 或 `< 500 kbps` 糊源，控制有效放大倍率 `<= 1.35×`；自动拦截 Apple M1/M2 不支持硬件解码的 `av1`/`vp9` 素材先转码 `H.264 High` 防黑屏；交付前必查至少 3 张 100% 原尺寸 `1080×1920` 关键帧锐度。
- **抖音官配音乐 + 精选影视原声台词轨模式（v1.2.2）**
  - 面向抖音等支持站内选配官方音乐的平台，支持输出**「不压歌曲 BGM、仅保留关键影视原声台词（其余段落静音）」**的专属音轨，严格对齐官方原曲时长与歌词节拍，发布选歌后自然呈现“音乐与经典台词交织”的回忆杀听感。

## 环境依赖

- **macOS 14+**（Apple Silicon M1 / M2 / M3 / M4），已安装 Xcode Command Line Tools（`swiftc`）
- **FFmpeg** 与 **SoX**：`brew install ffmpeg sox`
- **Python 3** 与 **Pillow**：`pip install Pillow`

## 安装方式

### 方式一：通过 `skills` CLI 安装
```bash
npx skills add niuwoai/macos-cinematic-mv
```

### 方式二：安装到 Antigravity / Claude Code / Codex
```bash
# 全局 Antigravity Skill 目录
git clone https://github.com/niuwoai/macos-cinematic-mv.git ~/.gemini/config/skills/macos-cinematic-mv

# 或项目级 .agents/skills/ 目录
git clone https://github.com/niuwoai/macos-cinematic-mv.git .agents/skills/macos-cinematic-mv
```

安装完成后，在新会话里直接对 Agent 说：
> “用 `macos-cinematic-mv` 把这个目录里的照片和歌曲做成一个好看的竖屏 MV。”

## 目录结构

```text
macos-cinematic-mv/
├── SKILL.md                        # Skill 主规范与 6 步端到端制作流
├── README.md / README.zh-CN.md     # 中英文说明文档
├── scripts/
│   ├── build_tools.sh              # 一键编译 3 个 macOS 原生 Swift 工具
│   ├── master_audio.sh             # SoX 零削波母带 + FFmpeg -14 LUFS 响度统一
│   ├── analyze_media.swift         # Accelerate vDSP 节拍分析 + Vision 录屏歌词 OCR
│   ├── analyze_photos.swift        # Vision 人脸定位 + 2.5D 前景人物遮罩生成
│   ├── mv_renderer.swift           # Metal + CoreImage + CoreText + VideoToolbox GPU 渲染器
│   ├── mv_cinema_frame_renderer.swift # 9:16 宽屏电影超清居中影院画幅 GPU 渲染器
│   └── make_qa_sheets.py           # 遮罩对照表 + 成片 40 格巡检图与首尾帧亮度校验
├── examples/
│   └── timeline_example.json       # 三幕式分镜时间线配置范例
└── references/
    └── storyboard_and_qa.md        # 三幕节奏表、镜头选型与排错速查手册
```

## 开源协议

[MIT](./LICENSE)
