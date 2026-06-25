#!/usr/bin/env bash
# One-line installer for the media-ingest skill (macOS / Linux with Homebrew).
#   curl -fsSL https://raw.githubusercontent.com/augelvin/media-ingest-skill/main/install.sh | bash
set -euo pipefail

REPO="https://raw.githubusercontent.com/augelvin/media-ingest-skill/main"
DEST="$HOME/.claude/skills/media-ingest"

echo "==> Installing the media-ingest skill into $DEST"

# 1. Homebrew is required to install the media tools.
if ! command -v brew >/dev/null 2>&1; then
  echo
  echo "Homebrew isn't installed yet. Run this one line, then run the installer again:"
  echo '  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'
  exit 1
fi

# 2. The media tools (safe to re-run; brew skips anything already installed).
echo "==> Installing media tools via Homebrew (this can take a few minutes)..."
brew install powershell ffmpeg yt-dlp gallery-dl python@3.12

# 3. The skill itself.
echo "==> Downloading skill files..."
mkdir -p "$DEST/tools"
curl -fsSL "$REPO/SKILL.md"            -o "$DEST/SKILL.md"
curl -fsSL "$REPO/tools/grab.ps1"      -o "$DEST/tools/grab.ps1"
curl -fsSL "$REPO/tools/transcribe.py" -o "$DEST/tools/transcribe.py"

# 4. The transcription engine, in its own isolated environment.
echo "==> Setting up the transcription engine..."
python3.12 -m venv "$DEST/tools/.venv"
"$DEST/tools/.venv/bin/pip" install -q -U pip faster-whisper

echo
echo "✅ Done!  Open Claude Code and type:   /media-ingest  <paste a link>"
