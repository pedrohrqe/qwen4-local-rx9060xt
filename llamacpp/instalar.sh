#!/usr/bin/env bash
# Baixa o llama.cpp oficial (binário pronto) para a pasta bin/. Linux e macOS.
# Uso: ./instalar.sh [vulkan|cuda|rocm|cpu]
#   Sem argumento: macOS usa Metal; Linux usa CUDA se houver nvidia-smi, senão Vulkan.
set -euo pipefail
cd "$(dirname "$0")"
OS=$(uname -s); ARCH=$(uname -m); A=x64; [ "$ARCH" = aarch64 ] || [ "$ARCH" = arm64 ] && A=arm64
CUDART=""
if [ "$OS" = Darwin ]; then
  [ "$A" = arm64 ] || { echo "Erro: só Macs com Apple Silicon (M1 ou mais novo) têm binário pronto."; exit 1; }
  PAT="bin-macos-arm64.tar.gz"
else
  B="${1:-}"
  if [ -z "$B" ]; then if command -v nvidia-smi > /dev/null 2>&1; then B=cuda; else B=vulkan; fi; fi
  case "$B" in
    cuda)   PAT="bin-ubuntu-cuda-13.5-$A.tar.gz"; CUDART="cudart-llama-b[0-9]*-$PAT" ;;
    rocm)   PAT="bin-ubuntu-rocm-10.0-x64.tar.gz" ;;
    vulkan) PAT="bin-ubuntu-vulkan-$A.tar.gz" ;;
    cpu)    PAT="bin-ubuntu-$A.tar.gz" ;;
    *) echo "Uso: $0 [vulkan|cuda|rocm|cpu]"; exit 2 ;;
  esac
fi
LIST=$(curl -fsSL 'https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=10')
URL=$(printf '%s' "$LIST" | grep -o "https://[^\"]*/llama-b[0-9]*-$PAT" | head -1)
[ -n "$URL" ] || { echo "Erro: não achei o arquivo $PAT nos releases do llama.cpp."; exit 1; }
mkdir -p bin
echo "Baixando $URL"
curl -fL --progress-bar -o bin/llama.tar.gz "$URL"
tar xzf bin/llama.tar.gz -C bin && rm bin/llama.tar.gz
if [ -n "$CUDART" ]; then
  CURL2=$(printf '%s' "$LIST" | grep -o "https://[^\"]*/$CUDART" | head -1)
  DIR=$(ls -d bin/llama-b*/ | sort -V | tail -1)
  [ -n "$CURL2" ] && curl -fL --progress-bar -o bin/cudart.tar.gz "$CURL2" && tar xzf bin/cudart.tar.gz -C "$DIR" --strip-components=1 && rm bin/cudart.tar.gz
fi
SERVER=$(ls -d bin/llama-b*/ | sort -V | tail -1)llama-server
"$SERVER" --version 2>&1 | tail -2
"$SERVER" --list-devices 2>&1 | tail -4
echo "Pronto: $SERVER"
