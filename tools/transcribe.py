"""Transcribe an audio/video file to text using faster-whisper (CPU, no GPU needed).

Called by tools/grab.ps1 when a clip has no subtitles. Writes a timestamped
transcript so Claude can read what was said. Handles Indonesian + English.

Usage:
    python transcribe.py <media_path> <out_txt_path> [lang|auto] [model_size]

    lang        : ISO code like "id" or "en", or "auto" to detect (default: auto)
    model_size  : tiny | base | small | medium | large-v3 (default: small)
"""
import sys
from faster_whisper import WhisperModel


def main() -> int:
    if len(sys.argv) < 3:
        print("usage: python transcribe.py <media> <out.txt> [lang|auto] [model]")
        return 1

    media = sys.argv[1]
    out_path = sys.argv[2]
    lang = sys.argv[3] if len(sys.argv) > 3 else "auto"
    model_size = sys.argv[4] if len(sys.argv) > 4 else "small"
    language = None if lang in ("auto", "", None) else lang

    # int8 keeps it light and fast on CPU; model auto-downloads on first run.
    model = WhisperModel(model_size, device="cpu", compute_type="int8")

    segments, info = model.transcribe(
        media,
        language=language,
        vad_filter=True,          # skip silence -> faster, cleaner
        beam_size=5,
    )

    lines = []
    for seg in segments:
        lines.append(f"[{seg.start:6.1f}s] {seg.text.strip()}")

    header = (
        f"# Transcript (Whisper {model_size})\n"
        f"# detected language: {info.language} "
        f"(confidence {info.language_probability:.2f})\n\n"
    )
    with open(out_path, "w", encoding="utf-8") as f:
        f.write(header)
        f.write("\n".join(lines) + "\n")

    print(f"Transcript written: {out_path} "
          f"({len(lines)} segments, lang={info.language})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
