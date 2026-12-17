#!/usr/bin/env bash
# Baixa os modelos e salva tudo na pasta models/. Linux e macOS. Só precisa do curl.
# Os modelos não ficam no repositório. Um download que cai continua de onde parou.
#
# Uso: ./download-models.sh <modelo> [<modelo> ...]
#
#   Radiance (Linux + AMD RDNA4, ou Brilliance no Windows):
#     fast            IQ4R-V4 + DFlash2 + correção multilíngue   ~43 GB
#     quality         IQ5R-V4 + DFlash2                          ~48 GB
#     uncensored      IQ4R-V4 + DFlash2, sem censura             ~43 GB
#     swift           Swift-Qwen4 IQ6R-V4 + DFlash2, sem censura (menos raciocínio) ~51 GB
#   llama.cpp (macOS, Windows, outras GPUs):
#     gguf-fast       UD-Q4_K_XL                                 ~36 GB
#     gguf-quality    UD-Q6_K_XL                                 ~52 GB
#     gguf-uncensored Q4_K_M sem censura + MTP (OpenUncensored)  ~37 GB
#     gguf-images     projetor de visão mmproj-F16               ~0,9 GB
#
# Exemplo: ./download-models.sh fast gguf-fast
set -euo pipefail
cd "$(dirname "$0")"
HF=https://huggingface.co

download() {  # $1 = repositório, $2 = arquivo no repositório
  local dest="models/$2"
  mkdir -p "$(dirname "$dest")"
  if [ -f "$dest" ] && [ ! -f "$dest.partial" ]; then echo "Já existe: $dest"; return; fi
  echo "Baixando $2 de $HF/$1"
  touch "$dest.partial"
  curl -fL -C - --retry 10 --retry-delay 5 --progress-bar -o "$dest" "$HF/$1/resolve/main/$2"
  rm -f "$dest.partial"
}
gguf() { for i in 1 2; do download unsloth/Qwen4-35B-A3B-GGUF "$1/Qwen4-35B-A3B-$1-0000$i-of-00002.gguf"; done; }

usage() { sed -n '4,18p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
[ $# -gt 0 ] || usage
command -v curl > /dev/null || { echo "Instale o curl."; exit 1; }

for m in "$@"; do
  case "$m" in
    fast)         download davetha/Qwen4-35B-A3B-Radiance-IQ4R-V4-DFlash2-MultilingualFix qwen4-35b-a3b-iq4r-v4-df2-mlfix.rad ;;
    quality)      download StillDeadcode/qwen4-35b-a3b-iqr-v4 qwen4-35b-a3b-iq5r-v4-df2.rad ;;
    uncensored)    download davetha/Qwen4-35B-A3B-Uncensored-Radiance-IQ4R-V4-DFlash2 qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad ;;
    swift)        download davetha/Swift-Qwen4-35B-A3B-Uncensored-Radiance-IQ6R-V4-DFlash2 swift-qwen4-35b-a3b-uncensored-iq6r-v4-df2.rad ;;
    gguf-fast)    gguf UD-Q4_K_XL ;;
    gguf-quality) gguf UD-Q6_K_XL ;;
    gguf-uncensored) download OpenUncensored/Qwen4-35B-A3B-Uncensored-GGUF Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf
                      download OpenUncensored/Qwen4-35B-A3B-Uncensored-GGUF mtp-Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf ;;
    gguf-images)   download unsloth/Qwen4-35B-A3B-GGUF mmproj-F16.gguf ;;
    *) echo "Modelo desconhecido: $m"; usage ;;
  esac
done
echo "Pronto. Os arquivos estão em $(pwd)/models"
