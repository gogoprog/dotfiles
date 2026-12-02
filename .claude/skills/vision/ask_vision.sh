#!/bin/sh
# usage: ask_vision.sh <image> "<prompt>"
# The image is always scaled down to 50% before sending, to speed up analysis.
HOST=${OLLAMA_HOST:-http://192.168.2.102:11434}
MODEL=${OLLAMA_VISION_MODEL:-qwen3.8:latest}
magick "$1" -resize 50% png:- | base64 -w0 | jq -Rs --arg m "$MODEL" --arg p "$2" \
  '{model:$m,stream:false,think:false,messages:[{role:"user",content:$p,images:[.]}]}' \
  | curl -s -m 300 "$HOST/api/chat" -d @- | jq -r '.message.content // .error'
