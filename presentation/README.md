# Presentation

* `GPU_FFT_Capstone.pptx`: the 12-slide deck. The speaker notes hold the full narration.
* `video/capstone_presentation.mp4`: about a 9-minute narrated video with burned-in captions (not committed, upload it to YouTube).
* `video/capstone_presentation.srt`: the captions, which you can also upload to YouTube as a subtitle track.

The narration is synthesized with a built-in Windows voice, so no voice or face
recording is needed.

## Rebuilding (Windows)

```powershell
python presentation\make_assets.py              # PGM results -> PNG assets
node presentation\build_deck.js                 # needs: npm install pptxgenjs
powershell -File presentation\render_slides.ps1 # slides -> PNG (uses PowerPoint)
powershell -File presentation\tts.ps1           # narration.json -> WAV per sentence
python presentation\make_video.py               # frames + audio -> MP4 + SRT (needs ffmpeg)
```

To change what is said, edit `narration.json` and rerun the last three steps.
`tts.ps1 -Voice "Microsoft David Desktop" -Rate 1` picks a different voice or speed.
