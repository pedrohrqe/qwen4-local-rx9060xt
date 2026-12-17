#!/usr/bin/env bash
# Para o Radiance (Qwen4 e Inkling) e o Open WebUI e libera a RAM e a VRAM.
cd "$(dirname "$0")" || exit 1
docker rm -f qwen4-radiance qwen4-webui inkling-radiance > /dev/null 2>&1 || true
echo "Parado."
