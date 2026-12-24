#!/usr/bin/env bash
set -euo pipefail

# Usage: master_audio.sh <source_media> <offset_sec> <duration_sec> <work_dir> [fade_out_sec]
SRC="$1"
OFFSET="$2"
DUR="$3"
WORK="$4"
FADE_OUT="${5:-2.2}"

mkdir -p "$WORK"

echo "[1/4] Extracting stereo WAV ($OFFSET s + $DUR s)..."
ffmpeg -y -hide_banner -loglevel warning -ss "$OFFSET" -i "$SRC" -t "$DUR" -vn -ac 2 -ar 48000 "$WORK/audio_raw_stereo.wav"

echo "[2/4] Extracting 22.05kHz mono WAV for FFT beat analysis..."
ffmpeg -y -hide_banner -loglevel warning -ss "$OFFSET" -i "$SRC" -t "$DUR" -vn -ac 1 -ar 22050 "$WORK/audio_mono.wav"

echo "[3/4] Mastering with SoX (gain-before-EQ for zero clipping + smooth fade)..."
sox "$WORK/audio_raw_stereo.wav" "$WORK/audio_sox.wav" \
  gain -3 \
  bass +0.8 120 0.7 \
  treble +0.6 8000 0.7 \
  fade h 0.12 0 "$FADE_OUT" \
  gain -n -1.5

echo "[4/4] Loudness normalizing to -14 LUFS / -1.5 dB TP..."
ffmpeg -y -hide_banner -loglevel warning -i "$WORK/audio_sox.wav" \
  -af "loudnorm=I=-14:TP=-1.5:LRA=9" -c:a aac -b:a 256k -ar 48000 "$WORK/audio_master.m4a"

ffmpeg -hide_banner -i "$WORK/audio_master.m4a" -af volumedetect -vn -f null - 2>&1 | grep -E "mean_volume|max_volume"
ffprobe -v error -show_entries format=duration -of default=nw=1 "$WORK/audio_master.m4a"
