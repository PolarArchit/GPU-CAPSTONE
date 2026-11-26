#!/usr/bin/env python3
"""Assemble the narrated, captioned presentation video.

Inputs (run render_slides.ps1 and tts.ps1 first):
  build/slides/slide_NN.png   slide images (1920x1080)
  build/audio/sNN_KK.wav      one narration clip per sentence
Outputs:
  video/capstone_presentation.mp4   1080p H.264 + AAC, captions burned in
  video/capstone_presentation.srt   the same captions, for uploading to YouTube

Needs Pillow and ffmpeg on PATH.
"""
import json
import os
import subprocess
import wave

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
BUILD = os.path.join(HERE, "build")
FRAMES = os.path.join(BUILD, "frames")
VIDEO = os.path.join(HERE, "video")

W, H = 1920, 1080
SLIDE_W, SLIDE_H = 1600, 900          # slide scaled into the top of the frame
SLIDE_X, SLIDE_Y = (W - SLIDE_W) // 2, 12
BG = (26, 29, 35)                     # matches the deck's dark colour
LEAD, GAP, TAIL = 0.6, 0.35, 0.9      # seconds of silence around sentences

FONT_PATHS = [r"C:\Windows\Fonts\segoeui.ttf", r"C:\Windows\Fonts\calibri.ttf",
              "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"]


def load_font(size):
    for p in FONT_PATHS:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def caption_text(sentence):
    return sentence.replace("CU FFT", "cuFFT")


def wrap(draw, text, font, max_w):
    lines, line = [], ""
    for word in text.split():
        trial = (line + " " + word).strip()
        if draw.textlength(trial, font=font) <= max_w:
            line = trial
        else:
            lines.append(line)
            line = word
    if line:
        lines.append(line)
    return lines


def make_frame(slide_png, caption, out_path, font):
    frame = Image.new("RGB", (W, H), BG)
    slide = Image.open(slide_png).convert("RGB").resize((SLIDE_W, SLIDE_H), Image.LANCZOS)
    frame.paste(slide, (SLIDE_X, SLIDE_Y))
    if caption:
        d = ImageDraw.Draw(frame)
        lines = wrap(d, caption, font, SLIDE_W - 40)
        line_h = font.size + 10
        band_top = SLIDE_Y + SLIDE_H
        y = band_top + (H - band_top - line_h * len(lines)) // 2
        for ln in lines:
            d.text((W // 2, y), ln, font=font, fill=(255, 255, 255), anchor="ma")
            y += line_h
    frame.save(out_path)


def srt_time(t):
    ms = int(round(t * 1000))
    h, ms = divmod(ms, 3600000)
    m, ms = divmod(ms, 60000)
    s, ms = divmod(ms, 1000)
    return f"{h:02}:{m:02}:{s:02},{ms:03}"


def main():
    slides = json.load(open(os.path.join(HERE, "narration.json"), encoding="utf-8"))
    os.makedirs(FRAMES, exist_ok=True)
    os.makedirs(VIDEO, exist_ok=True)
    for f in os.listdir(FRAMES):
        os.remove(os.path.join(FRAMES, f))

    font = load_font(38)
    params = None
    pcm = bytearray()
    segments = []  # (frame_path, duration)
    captions = []  # (start, end, text)
    t = 0.0

    def add_silence(sec):
        nonlocal t
        n = int(round(sec * params.framerate))
        pcm.extend(b"\x00" * n * params.sampwidth * params.nchannels)
        t += n / params.framerate
        return n / params.framerate

    for i, slide in enumerate(slides, start=1):
        slide_png = os.path.join(BUILD, "slides", f"slide_{i:02}.png")
        for k, sentence in enumerate(slide["sentences"], start=1):
            with wave.open(os.path.join(BUILD, "audio", f"s{i:02}_{k:02}.wav")) as w:
                if params is None:
                    params = w.getparams()
                data = w.readframes(w.getnframes())
                dur = w.getnframes() / w.getframerate()
            frame_path = os.path.join(FRAMES, f"f{i:02}_{k:02}.png")
            make_frame(slide_png, caption_text(sentence), frame_path, font)

            start = t
            pre = add_silence(LEAD if k == 1 else GAP)
            speech_start = t
            pcm.extend(data)
            t += dur
            post = add_silence(TAIL) if k == len(slide["sentences"]) else 0.0
            segments.append((frame_path, pre + dur + post))
            captions.append((speech_start, t, caption_text(sentence)))
            del start

    audio_path = os.path.join(BUILD, "narration.wav")
    with wave.open(audio_path, "wb") as w:
        w.setparams(params)
        w.writeframes(bytes(pcm))

    concat = os.path.join(BUILD, "frames.txt")
    with open(concat, "w", encoding="utf-8") as f:
        for path, dur in segments:
            f.write(f"file '{path.replace(os.sep, '/')}'\nduration {dur:.4f}\n")
        f.write(f"file '{segments[-1][0].replace(os.sep, '/')}'\n")  # concat demuxer quirk

    srt = os.path.join(VIDEO, "capstone_presentation.srt")
    with open(srt, "w", encoding="utf-8") as f:
        for n, (a, b, text) in enumerate(captions, start=1):
            f.write(f"{n}\n{srt_time(a)} --> {srt_time(b)}\n{text}\n\n")

    mp4 = os.path.join(VIDEO, "capstone_presentation.mp4")
    subprocess.run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "concat", "-safe", "0", "-i", concat,
        "-i", audio_path,
        "-c:v", "libx264", "-preset", "medium", "-tune", "stillimage", "-crf", "20",
        "-r", "30", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "160k", "-ar", "44100",
        "-shortest", "-movflags", "+faststart", mp4,
    ], check=True)
    print(f"wrote {mp4}  ({t / 60:.1f} min)")
    print(f"wrote {srt}")


if __name__ == "__main__":
    main()
