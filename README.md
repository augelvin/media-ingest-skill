# media-ingest

A skill for [Claude Code](https://claude.com/claude-code) that lets you **paste a video link and
have Claude actually understand it.**

Claude can't watch videos or hear audio. This turns any TikTok, Instagram Reel/post, YouTube
video, X/Twitter post, podcast, or photo carousel into text Claude *can* read — the caption, a
full transcript, and snapshots of the video — so you can ask it to summarize, learn from, or break
down anything you paste.

---

## Install (one line)

Paste this into your Mac or Linux Terminal and press Enter:

```
curl -fsSL https://raw.githubusercontent.com/augelvin/media-ingest-skill/main/install.sh | bash
```

That's it. It sets everything up for you.

> **First time using Terminal?** It's the black app called **Terminal** (press `Cmd+Space`, type
> "Terminal"). Paste the line above, hit Enter, and wait — it may take a few minutes the first time.
>
> If it says *"Homebrew isn't installed"*, it will show you one more line to paste first. Run that,
> then run the line above again.

---

## Use

Open Claude Code, type `/media-ingest`, and paste a link:

```
/media-ingest https://www.tiktok.com/@someone/video/123456
```

Claude fetches it, reads it, and tells you what's in it. Ask follow-up questions like
"summarize the main points" or "what's the hook in the first 3 seconds?"

**Locked / private posts (Instagram, X):** if a link fails because it needs a login, just tell
Claude *"try again with my browser cookies"* and it will retry using your logged-in browser.

---

## What it can't do (honest limits)

- It reads the **text and snapshots** of a video, not the video itself — so very visual,
  no-words clips give it less to work with.
- It can't see **private analytics** (your own TikTok/IG view-time, sales, etc.) — those aren't
  public.
- **Spotify** links can't be downloaded (copy-protected) — paste the YouTube or Apple Podcasts
  version instead.

---

## Windows users

The one-line installer is macOS/Linux only. On Windows, install
[Python](https://www.python.org/downloads/), [ffmpeg](https://www.gyan.dev/ffmpeg/builds/),
`yt-dlp`, and `gallery-dl`, then copy `SKILL.md` + the `tools/` folder into
`%USERPROFILE%\.claude\skills\media-ingest\` and build the venv (`python -m venv tools\.venv` →
`tools\.venv\Scripts\pip install faster-whisper`). See `SKILL.md` for details.

## License

MIT
