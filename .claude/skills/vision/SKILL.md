---
name: vision
description: Analyze an image (screenshot, sprite, UI mockup) by sending it to a Qwen vision model on the local Ollama server. Use when asked to look at, describe, check, or compare a picture, or to confirm visually that a change renders correctly.
---

# Vision via Ollama (Qwen)

Images are analyzed by `qwen3.8:latest` on the Ollama server at `http://192.168.2.102:11434`.

```sh
~/.claude/skills/vision/ask_vision.sh <image> "<prompt>"
```

- Prints the model's answer to stdout (or the server error).
- Override with env vars `OLLAMA_HOST` and `OLLAMA_VISION_MODEL`. The model must have the `vision` capability (check with `curl $OLLAMA_HOST/api/show -d '{"model":"..."}' | jq .capabilities`).
- Thinking is disabled for speed. Allow up to 300s per call.
- Ask specific questions ("is the health bar visible top-left?") rather than "describe"; the model is a second opinion, so verify critical claims yourself.
- The script **always scales the image down to 50%** (ImageMagick `magick -resize 50%`) before sending, to speed up analysis. Don't pre-shrink or bypass this; pass the full-size screenshot.
- One image per call. Needs `curl`, `jq`, `base64`, `magick`.

## Always use Qwen, never read screenshots yourself

**Rule:** analyze every screenshot or image with `ask_vision.sh`. Never open an
image with the Read tool (it is far more expensive and bypasses this skill).

- Constrain replies in the prompt ("Reply in ONE line, max 25 words").
- Qwen can be wrong (it has misreported highlighted options and screen state).
  Do not fall back to reading the image: re-ask with a more specific, narrower
  question, or confirm via the game log / the next screenshot.
