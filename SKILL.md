---
name: media-ingest
description: "When the user pastes a media link (TikTok, Instagram Reel/post, YouTube, X/Twitter, a podcast, a carousel/slideshow) and wants the agent to learn from it, summarize it, or save it. Also use when the user says 'ingest this video/reel,' 'learn from this,' 'what does this video say,' 'break down this reel,' 'save this clip,' or simply drops a TikTok/Instagram/YouTube URL with little or no other text. Converts any video/audio/image post into text (caption + transcript) and images (frames/slides) via tools/grab.ps1 so the agent can read it."
metadata:
  version: 1.0.0
---

# Media Ingest — paste a link → readable text + frames

The user **pastes a media link in chat** (or drops a file); you fetch it. They never run a command themselves. You cannot watch video or hear audio — the pipeline converts media into the two things you *can* read: **text** (caption + transcript) and **images** (video frames or slideshow slides).

Pipeline tools (installed by `install.sh`): `yt-dlp`, `gallery-dl`, `faster-whisper` (in the skill's `tools/.venv`) + `ffmpeg`, run by PowerShell. Orchestration lives in this skill's `tools/grab.ps1` (+ `tools/transcribe.py`).

## 1. Fetch
Run this exact command (absolute path — the script lives in the skill folder, not the user's project):
```
pwsh "$HOME/.claude/skills/media-ingest/tools/grab.ps1" "<url>"
```
- If your harness already runs PowerShell with `-ExecutionPolicy Bypass`, do NOT add it again (some safety classifiers block the duplicate flag).
- It detects the platform and writes a clip folder under `$HOME/.claude/skills/media-ingest/clips/<date>-<slug>-<hash>/`: `meta.md` (url, author, date, public stats, caption), `transcript.txt` (from subtitles, or Whisper if none), `frames/` (video keyframes), `media.info.json`, and the source media. The script prints the full output path when it finishes — read the files from there.
- Whisper downloads its model on first use. YouTube may warn about a missing JS runtime but still works — if YouTube ever fully fails, install `deno`.

## 2. Handle the awkward sources
- **TikTok photo posts / IG carousels** (image, not video): automatic — when yt-dlp finds no video, `grab.ps1` falls back to `gallery-dl` and saves slides as `01.jpg`, `02.jpg`, …. The caption/on-slide text lives in the images; read the slides.
- **Auth-walled (Instagram / X / private):** if the fetch fails, retry with `-Cookies edge` (or `chrome`/`firefox`) to use that browser's logged-in cookies.
- **Spotify:** DRM, not downloadable — ask for the YouTube/Apple/RSS version of the episode, or its transcript.
- **Universal fallback:** the user drops a screenshot / PDF / audio file into a `clips/<name>/` folder and you read that.

## 3. Read it
Read `meta.md`, `transcript.txt`, and the `frames/` (or slide) images. That's the ingested content — summarize, answer, or file it into whatever notes/wiki system you use. (This skill stops at "made the media readable"; wire the downstream however you like.)

## 4. Clean up (optional)
The heavy media (`media.*`, thumbnail, `frames/`) can be deleted once you've read it — `meta.md` keeps the `source_url` so visuals can be re-fetched on demand. Keep `transcript.txt`, `meta.md`, `media.info.json`.

PowerShell to clean one clip:
```
$keep=@('transcript.txt','meta.md','media.info.json')
Get-ChildItem -LiteralPath "<clipdir>" -Force | Where-Object { $_.Name -notin $keep } | Remove-Item -Recurse -Force
```

## Limits (state honestly to the user)
- No direct video/audio "watching" — only the extracted text + frames.
- No private platform analytics (TikTok Studio / IG insights) — not scrapable.
- Whisper is good but imperfect on slang and code-switching — cross-check with the frames + caption.
