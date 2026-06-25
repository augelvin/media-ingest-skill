# media-ingest skill

A Claude Code (or any agent) skill that turns a pasted media link — TikTok, Instagram
Reel/post, YouTube, X/Twitter, a podcast, a carousel — into **readable text + image frames**.
Agents can't watch video or hear audio; this extracts the caption, a transcript (real subtitles
or Whisper), and downscaled keyframes so the agent can actually read the content.

## Install

1. **Copy the skill into your agent's skills dir** (Claude Code example):
   ```
   cp SKILL.md  ~/.claude/skills/media-ingest/SKILL.md   # or <project>/.claude/skills/...
   cp -r tools  <your-project>/tools
   ```
   `grab.ps1` writes output to `clips/` next to the `tools/` folder, so keep `tools/` at your
   project root.

2. **Install the external tools** (these can't be bundled):

   | Tool | Used for | Install |
   |---|---|---|
   | **PowerShell** | runs `grab.ps1` | macOS/Linux: `brew install powershell` / [docs](https://learn.microsoft.com/powershell/scripting/install/installing-powershell); Windows 5.1 is built in |
   | **Python 3.12+** | the `tools/.venv` for Whisper | python.org / `brew install python` / `winget install Python.Python.3.12` |
   | **ffmpeg** | audio extraction + keyframes | `brew install ffmpeg` / `winget install Gyan.FFmpeg` |
   | **yt-dlp** | download video/audio + subtitles | `pip install -U yt-dlp` |
   | **gallery-dl** | image/carousel/slideshow posts | `pip install -U gallery-dl` |
   | **faster-whisper** | transcription when no subtitles | into the venv below (NOT global) |

3. **Build the transcription venv:**
   ```
   cd tools
   python3.12 -m venv .venv
   .venv/bin/pip install -U faster-whisper        # Windows: .venv\Scripts\pip install -U faster-whisper
   ```

## Use

Just paste a link to your agent and ask it to ingest/summarize it. The skill's description
triggers it; the agent runs:
```
pwsh tools/grab.ps1 "https://www.tiktok.com/@user/video/123"
pwsh tools/grab.ps1 "https://www.instagram.com/reel/abc/" -Cookies edge   # auth-walled
```
Output lands in `clips/<date>-<slug>-<hash>/` as `meta.md`, `transcript.txt`, `frames/`.

See `SKILL.md` for the full per-platform behaviour, the cookie/Spotify/carousel caveats, and the
honest limits.

## License

MIT
