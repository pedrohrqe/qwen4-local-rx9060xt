#!/usr/bin/env bash
# Baixa os modelos .rad para a pasta models/. Os modelos não ficam no repositório.
# Uso: ./baixar-modelos.sh rapido | qualidade | sem-censura | todos
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p models

baixar() {  # $1 = repositório no Hugging Face, $2 = arquivo
  if [ -f "models/$2" ]; then echo "Já existe: models/$2"; return; fi
  echo "Baixando $2 de https://huggingface.co/$1 ..."
  if command -v hf > /dev/null 2>&1 && hf version > /dev/null 2>&1; then
    hf download "$1" "$2" --local-dir models
  elif command -v uvx > /dev/null 2>&1; then
    uvx --from 'huggingface_hub[hf_xet]' hf download "$1" "$2" --local-dir models
  else
    echo "Instale o uv (https://docs.astral.sh/uv/) ou o huggingface_hub (pip install -U 'huggingface_hub[hf_xet]')."; exit 1
  fi
}

case "${1:-}" in
  rapido)      baixar davetha/Qwen4-35B-A3B-Radiance-IQ4R-V4-DFlash2-MultilingualFix qwen4-35b-a3b-iq4r-v4-df2-mlfix.rad ;;
  qualidade)   baixar StillDeadcode/qwen4-35b-a3b-iqr-v4 qwen4-35b-a3b-iq5r-v4-df2.rad ;;
  sem-censura) baixar davetha/Qwen4-35B-A3B-Uncensored-Radiance-IQ4R-V4-DFlash2 qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad ;;
  todos)       "$0" rapido; "$0" qualidade; "$0" sem-censura ;;
  *) echo "Uso: $0 rapido | qualidade | sem-censura | todos"; exit 2 ;;
esac
