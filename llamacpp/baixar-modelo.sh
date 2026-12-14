#!/usr/bin/env bash
# Baixa o Qwen4-35B-A3B em GGUF (Unsloth) para modelos/. Linux e macOS. Só precisa do curl.
# Uso: ./baixar-modelo.sh [rapido|qualidade|imagens]
#   rapido    UD-Q4_K_XL, ~36 GB (padrão)
#   qualidade UD-Q6_K_XL, ~52 GB
#   imagens   projetor de visão mmproj-F16, ~0,9 GB (use junto com um dos outros)
set -euo pipefail
cd "$(dirname "$0")"
REPO=https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/resolve/main
baixar() {  # $1 = caminho no repositório
  mkdir -p "modelos/$(dirname "$1")"
  echo "Baixando $1"
  curl -fL -C - --retry 5 --progress-bar -o "modelos/$1" "$REPO/$1"
}
quant() { for i in 1 2; do baixar "$1/Qwen4-35B-A3B-$1-0000$i-of-00002.gguf"; done; }
case "${1:-rapido}" in
  rapido)    quant UD-Q4_K_XL ;;
  qualidade) quant UD-Q6_K_XL ;;
  imagens)   baixar mmproj-F16.gguf ;;
  *) echo "Uso: $0 [rapido|qualidade|imagens]"; exit 2 ;;
esac
