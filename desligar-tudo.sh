#!/usr/bin/env bash
# Para o Radiance e o Open WebUI e libera a RAM e a VRAM.
docker rm -f qwen4-radiance qwen4-webui > /dev/null 2>&1 || true
echo "Parado."
