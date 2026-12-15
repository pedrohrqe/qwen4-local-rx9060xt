#!/usr/bin/env bash
# Liga o Qwen4 com o llama.cpp (Linux e macOS). Para com Ctrl+C.
# Uso: ./start.sh [uncensored|fast|quality|agents] [contexto] [--images] [opções extras do llama-server]
#   contexto   número inteiro ou com "k" (32k = 32768). Padrão 262144 (256K).
#              Menos contexto = mais camadas na GPU = mais velocidade (~36 tok/s com 256K, ~44 com 32K).
#   fast       UD-Q4_K_XL, 1 agente, 256K de contexto
#   quality    UD-Q6_K_XL, 1 agente, 256K de contexto
#   agents     UD-Q4_K_XL, 3 agentes ao mesmo tempo, 256K de contexto somados (compartilhados)
#   uncensored   Q4_K_M sem censura (OpenUncensored), 1 agente. Padrão. Não testado.
#   --images   liga a visão (precisa de ../download-models.sh gguf-images)
# Variáveis: QWEN4_PORT (padrão 8000)
#   QWEN4_CPU_MOE  camadas com experts na RAM, não na GPU. Padrão para GPU de 16 GB: 18 (16K) a 28 (256K);
#                  0 no Mac. GPU de 24 GB: use ~8. GPU de 12 GB: use ~32. Se faltar VRAM, aumente o valor.
set -euo pipefail
cd "$(dirname "$0")"
PROFILE_NAME="${1:-uncensored}"; [ $# -gt 0 ] && shift
CTX=262144
if [[ "${1:-}" =~ ^[0-9]+[kK]?$ ]]; then
  CTX="$1"; shift
  case "$CTX" in *[kK]) CTX=$(( ${CTX%[kK]} * 1024 )) ;; esac
fi
DIR=$(ls -d bin/llama-b*/ 2>/dev/null | sort -V | tail -1 || true)
SERVER="${DIR}llama-server"
[ -n "$DIR" ] && [ -x "$SERVER" ] || { echo "Rode ./install.sh primeiro."; exit 1; }
QUANT=UD-Q4_K_XL; NP=1; EXTRA=(); LOAD_MODE=none; MODEL_FILE=""; MTP=(--spec-type draft-mtp --spec-draft-n-max 2)
# Camadas com experts na RAM, medidas numa GPU de 16 GB: menos contexto deixa mais VRAM para os experts.
if   [ "$CTX" -le 16384 ];  then CPU_MOE=18
elif [ "$CTX" -le 32768 ];  then CPU_MOE=20
elif [ "$CTX" -le 65536 ];  then CPU_MOE=22
elif [ "$CTX" -le 131072 ]; then CPU_MOE=24
else CPU_MOE=28; fi
case "$PROFILE_NAME" in
  fast) ;;
  quality) QUANT=UD-Q6_K_XL ;;
  agents) NP=3; LOAD_MODE=mmap; CPU_MOE=28; EXTRA+=(--kv-unified) ;;  # mmap: com none, 3 slots estouram a VRAM/GTT
  uncensored)
    QUANT=Q4_K_M-uncensored; MODEL_FILE=../models/Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf
    # Este GGUF traz a cabeça MTP num arquivo separado. Sem o arquivo, o servidor liga sem previsão de tokens.
    if [ -f ../models/mtp-Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf ]; then
      MTP+=(-md ../models/mtp-Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf)
    else MTP=(--spec-type none); fi ;;
  *) echo "Uso: $0 [fast|quality|agents|uncensored] [contexto] [--images]"; exit 2 ;;
esac
[ "$(uname -s)" = Darwin ] && CPU_MOE=0  # memória unificada
CPU_MOE="${QWEN4_CPU_MOE:-$CPU_MOE}"
if [ "${1:-}" = "--images" ]; then
  shift
  [ -f ../models/mmproj-F16.gguf ] || { echo "Rode ../download-models.sh gguf-images"; exit 1; }
  EXTRA+=(--mmproj ../models/mmproj-F16.gguf)
fi
[ -n "$MODEL_FILE" ] || MODEL_FILE="../models/$QUANT/Qwen4-35B-A3B-$QUANT-00001-of-00002.gguf"
[ -f "$MODEL_FILE" ] || { echo "Modelo não encontrado. Rode ../download-models.sh gguf-${PROFILE_NAME/agents/fast}"; exit 1; }
echo "Perfil $PROFILE_NAME ($QUANT), contexto $CTX, $CPU_MOE camadas de experts na RAM. API: http://127.0.0.1:${QWEN4_PORT:-8000}/v1  (modelo: qwen4)"
# -ncmoe: os experts das primeiras N camadas ficam na RAM, o resto na GPU.
# -ot per_layer_token_embd=CPU + --lazy-mode on: a tabela n-gram (engram) fica fora da GPU e é lida sob demanda.
exec "$SERVER" -m "$MODEL_FILE" -a qwen4,qwen4-agentes \
  --host 127.0.0.1 --port "${QWEN4_PORT:-8000}" \
  -c "$CTX" -np "$NP" -fa on -ctk q8_0 -ctv q8_0 \
  -ncmoe "$CPU_MOE" --load-mode "$LOAD_MODE" --lazy-mode on -ot per_layer_token_embd=CPU \
  "${MTP[@]}" \
  --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0 --jinja \
  ${EXTRA[@]+"${EXTRA[@]}"} "$@"
