<#
.SYNOPSIS
  Fetch any media link into clips/<date>-<slug>/ as text + images that Claude can read.

.DESCRIPTION
  Claude runs this script when the user pastes a link. The user never runs it themselves.
  One unified pipeline handles every supported source; the only differences are small branches:

    - YouTube        : grabs existing subtitles (usually no Whisper needed)
    - TikTok / Reel  : downloads video, Whisper-transcribes audio, extracts keyframes
    - Tweet / X      : video if present; otherwise use the info.json/description + screenshots
    - Spotify        : NOT downloadable (DRM) -> exits with guidance to use the YouTube/RSS version
    - Carousel/images: handle separately with gallery-dl (this script targets single media items)

  Output per clip:
    media.*            the downloaded video/audio (kept for re-processing; can be deleted)
    media.info.json    full metadata from yt-dlp (caption/description, public stats, date)
    media.<lang>.srt   subtitles if the platform had them
    transcript.txt     readable transcript (from subs, or Whisper if none)
    frames/            downscaled keyframes for on-screen text + visuals
    meta.md            short human/Claude summary (url, author, date, public stats)

.PARAMETER Url
  The media link to fetch.

.PARAMETER Cookies
  Browser name for --cookies-from-browser (edge | chrome | firefox). Use when a public
  fetch fails on Instagram / X / age-gated content.

.PARAMETER NoFrames
  Skip keyframe extraction (e.g. talking-head YouTube where the transcript is enough).

.PARAMETER WhisperModel
  faster-whisper model size: tiny | base | small | medium | large-v3 (default: small).

.PARAMETER Lang
  Language hint for Whisper ("id", "en", or "auto" to detect). Default: auto.

.EXAMPLE
  pwsh tools/grab.ps1 "https://www.tiktok.com/@user/video/123"
  pwsh tools/grab.ps1 "https://www.instagram.com/reel/abc/" -Cookies edge
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Url,
    [string]$Cookies,
    [switch]$NoFrames,
    [string]$WhisperModel = "small",
    [string]$Lang = "auto"
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot  = Split-Path -Parent $scriptDir
$clipsRoot = Join-Path $repoRoot "clips"

# ffmpeg may not be on PATH right after a winget install (shell needs a restart),
# so resolve it directly: PATH first, then the winget package folder.
function Resolve-FFmpeg {
    $cmd = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $pkgRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    if (Test-Path $pkgRoot) {
        $found = Get-ChildItem -Path $pkgRoot -Recurse -Filter ffmpeg.exe -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if ($found) { return $found.FullName }
    }
    return $null
}

# --- platform detection from the URL host ---
$uri = [System.Uri]$Url
$hostName = $uri.Host -replace '^www\.', ''
$platform = switch -Regex ($hostName) {
    'tiktok\.com'              { 'tiktok';    break }
    'instagram\.com'          { 'instagram'; break }
    '(youtube\.com|youtu\.be)'{ 'youtube';   break }
    '(twitter\.com|x\.com)'   { 'twitter';   break }
    'open\.spotify\.com'      { 'spotify';   break }
    'linkedin\.com'           { 'linkedin';  break }
    default                   { 'web' }
}

# Spotify is DRM-encrypted and cannot be downloaded by yt-dlp.
if ($platform -eq 'spotify') {
    Write-Host "SPOTIFY_UNSUPPORTED: Spotify streams are DRM-encrypted and cannot be downloaded."
    Write-Host "Fix: paste the YouTube / Apple Podcasts / RSS version of this episode, or copy"
    Write-Host "     Spotify's built-in transcript, or drop a local audio file into raw/clips/."
    exit 2
}

# --- build target folder: raw/clips/<date>-<platform>-<lastsegment> ---
$datePart = Get-Date -Format 'yyyy-MM-dd'
$lastSeg  = ($uri.AbsolutePath.TrimEnd('/') -split '/')[-1]
if ([string]::IsNullOrWhiteSpace($lastSeg)) { $lastSeg = $uri.Query.TrimStart('?') }
$slug = (("$platform-$lastSeg") -replace '[^a-zA-Z0-9\-_]', '-') -replace '-+', '-'
$slug = $slug.Trim('-')
if ($slug.Length -gt 50) { $slug = $slug.Substring(0, 50).Trim('-') }
# short URL hash keeps same-day clips from the same path (e.g. youtube /watch) distinct
$sha  = New-Object System.Security.Cryptography.SHA1Managed
$hash = ([System.BitConverter]::ToString(
    $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Url))) -replace '-', '').Substring(0, 6).ToLower()
$dir = Join-Path $clipsRoot "$datePart-$slug-$hash"
New-Item -ItemType Directory -Force -Path $dir | Out-Null

# --- download with yt-dlp ---
$outTmpl = Join-Path $dir "media.%(ext)s"
$ytArgs = @(
    '--write-info-json',
    '--write-subs', '--write-auto-subs',
    '--sub-langs', 'id,en,en-US,en-orig,id-orig',
    '--convert-subs', 'srt',
    '--write-thumbnail',
    '--no-playlist',
    '--retries', '3',
    '-o', $outTmpl
)
# yt-dlp needs ffmpeg for subtitle conversion + format merging; point it at the resolved binary.
$ffmpeg = Resolve-FFmpeg
if ($ffmpeg) { $ytArgs += @('--ffmpeg-location', $ffmpeg) }
if ($Cookies) { $ytArgs += @('--cookies-from-browser', $Cookies) }
$ytArgs += $Url

Write-Host "Fetching ($platform): $Url"
& yt-dlp @ytArgs
$ytExit = $LASTEXITCODE

# --- locate downloaded artefacts ---
$videoFile = Get-ChildItem -Path $dir -File |
    Where-Object { $_.Extension -in '.mp4', '.mkv', '.webm', '.mov', '.m4a', '.mp3', '.opus' } |
    Select-Object -First 1
$subFiles = @(Get-ChildItem -Path $dir -File |
    Where-Object { $_.Extension -in '.srt', '.vtt' } | Sort-Object Extension)  # .srt before .vtt
$infoFile = Get-ChildItem -Path $dir -File -Filter *.info.json -ErrorAction SilentlyContinue |
    Select-Object -First 1
$imgFiles = @(Get-ChildItem -Path $dir -File |
    Where-Object { $_.Extension -in '.jpg', '.jpeg', '.png' -and $_.BaseName -notlike 'media' })

# TikTok /photo/ and IG carousels are image posts, not video -> yt-dlp can't fetch them.
# Fall back to gallery-dl, which handles slideshow/photo posts.
if (-not $videoFile -and $imgFiles.Count -eq 0 -and $platform -in @('tiktok', 'instagram')) {
    if (Get-Command gallery-dl -ErrorAction SilentlyContinue) {
        Write-Host "No video found - trying gallery-dl for image/slideshow post..."
        # short filenames (01.jpg, 02.jpg, ...) - gallery-dl's default embeds the whole
        # caption, blowing past Windows' 260-char path limit (breaks delete/handling).
        $gdlArgs = @('-D', $dir, '--filename', '{num:>02}.{extension}')
        if ($Cookies) { $gdlArgs += @('--cookies-from-browser', $Cookies) }
        $gdlArgs += $Url
        & gallery-dl @gdlArgs
        $imgFiles = @(Get-ChildItem -Path $dir -File |
            Where-Object { $_.Extension -in '.jpg', '.jpeg', '.png' -and $_.BaseName -notlike 'media' })
    }
}

# Abort only if nothing usable downloaded. A non-zero exit *with* artefacts
# (e.g. a subtitle-conversion hiccup) is not fatal.
if (-not $videoFile -and $subFiles.Count -eq 0 -and -not $infoFile -and $imgFiles.Count -eq 0) {
    Write-Host ""
    Write-Host "FETCH_FAILED (yt-dlp exit $ytExit). If this is Instagram/X/private, retry with -Cookies edge."
    Write-Host "Folder kept for inspection: $dir"
    if ($ytExit -eq 0) { $ytExit = 1 }
    exit $ytExit
}
if ($ytExit -ne 0) {
    Write-Host "Note: yt-dlp exited $ytExit but usable files downloaded - continuing."
}

# --- transcript: prefer real subtitles, else Whisper ---
$transcript = Join-Path $dir "transcript.txt"
if ($subFiles.Count -gt 0) {
    Copy-Item $subFiles[0].FullName $transcript -Force
    Write-Host "Transcript from subtitles: $($subFiles[0].Name)"
}
elseif ($videoFile -and $imgFiles.Count -eq 0) {
    # transcribe real video / audio-only podcasts, but NOT slideshow background music
    Write-Host "No subtitles -> transcribing with Whisper ($WhisperModel) ..."
    $pyExe = if ($IsWindows) { Join-Path $scriptDir ".venv\Scripts\python.exe" } else { Join-Path $scriptDir ".venv/bin/python" }
    & $pyExe (Join-Path $scriptDir "transcribe.py") $videoFile.FullName $transcript $Lang $WhisperModel
}
elseif ($imgFiles.Count -gt 0) {
    Write-Host "Image/slideshow post - text is on the slides; skipping audio transcription."
}
else {
    Write-Host "No video/audio and no subtitles downloaded. See files below."
}

# --- keyframes for on-screen text + visuals ---
$isVideo = $videoFile -and ($videoFile.Extension -in '.mp4', '.mkv', '.webm', '.mov')
if ($isVideo -and -not $NoFrames) {
    $ffmpeg = Resolve-FFmpeg
    if ($ffmpeg) {
        $framesDir = Join-Path $dir "frames"
        New-Item -ItemType Directory -Force -Path $framesDir | Out-Null
        $fpattern = Join-Path $framesDir "frame-%03d.jpg"
        # ~1 frame every 2.5s, downscaled, capped at 40 frames
        & $ffmpeg -hide_banner -loglevel error -i $videoFile.FullName `
            -vf "fps=1/2.5,scale=720:-2" -frames:v 40 -q:v 4 $fpattern
        $n = @(Get-ChildItem $framesDir -Filter *.jpg -ErrorAction SilentlyContinue).Count
        Write-Host "Extracted $n frames."
    }
    else {
        Write-Host "ffmpeg not found - skipping frames (restart shell so winget's PATH applies)."
    }
}

# --- meta.md summary from info.json ---
if ($infoFile) {
    $info = Get-Content $infoFile.FullName -Raw -Encoding utf8 | ConvertFrom-Json
    function F($v) { if ($null -eq $v -or "$v" -eq "") { "-" } else { "$v" } }
    $up = "$($info.upload_date)"
    if ($up -match '^\d{8}$') { $up = "{0}-{1}-{2}" -f $up.Substring(0,4), $up.Substring(4,2), $up.Substring(6,2) }
    $lines = @(
        "---",
        "source_url: $(F $info.webpage_url)",
        "platform: $platform",
        "author: $(F $info.uploader)$(if ($info.uploader_id) { " ($($info.uploader_id))" })",
        "title: $(F $info.title)",
        "upload_date: $(F $up)",
        "duration_sec: $(F $info.duration)",
        "fetched: $(Get-Date -Format 'yyyy-MM-dd HH:mm')",
        "---",
        "",
        "## Public stats (scraped; NOT private analytics)",
        "- views: $(F $info.view_count)",
        "- likes: $(F $info.like_count)",
        "- comments: $(F $info.comment_count)",
        "- shares/reposts: $(F $info.repost_count)",
        "",
        "## Caption / description",
        "",
        "$(F $info.description)"
    )
    Set-Content -Path (Join-Path $dir "meta.md") -Value $lines -Encoding utf8
    Write-Host "Wrote meta.md"
}
elseif ($imgFiles.Count -gt 0) {
    # Image/slideshow post fetched via gallery-dl - no yt-dlp info.json.
    $lines = @(
        "---",
        "source_url: $Url",
        "platform: $platform",
        "type: image/slideshow post",
        "image_count: $($imgFiles.Count)",
        "fetched: $(Get-Date -Format 'yyyy-MM-dd HH:mm')",
        "---",
        "",
        "Slideshow/photo post. The caption and on-slide text live in the image files - read the",
        "slides directly. Slide files:",
        ""
    )
    $lines += ($imgFiles | ForEach-Object { "- " + $_.Name })
    Set-Content -Path (Join-Path $dir "meta.md") -Value $lines -Encoding utf8
    Write-Host "Wrote meta.md (image post)"
}

# --- report what was produced ---
Write-Host ""
Write-Host "DONE -> $dir"
Get-ChildItem $dir -Recurse -File | ForEach-Object {
    "  " + $_.FullName.Substring($dir.Length + 1)
}
