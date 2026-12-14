#!/usr/bin/env bash
# Liga o Qwen4 com o llama.cpp (Linux e macOS). Para com Ctrl+C.
# Uso: ./start.sh [rapido|qualidade|agentes] [--imagens] [opções extras do llama-server]
#   rapido     UD-Q4_K_XL, 1 agente, 256K de contexto
#   qualidade  UD-Q6_K_XL, 1 agente, 256K de contexto
#   agentes    UD-Q4_K_XL, 3 agentes ao mesmo tempo, 256K de contexto somados (compartilhados)
#   --imagens  liga a visão (precisa de ../download-models.sh gguf-imagens)
# Variáveis: QWEN4_CTX (contexto, padrão 262144), QWEN4_PORTA (padrão 8000)
#   QWEN4_CPU_MOE  camadas com experts na RAM, não na GPU (padrão: 0 no Mac, 28 no Linux).
#                  GPU de 24 GB: use ~8. GPU de 12 GB: use ~32. Se faltar VRAM, aumente o valor.
set -euo pipefail
cd "$(dirname "$0")"
PERFIL="${1:-rapido}"; [ $# -gt 0 ] && shift
DIR=$(ls -d bin/llama-b*/ 2>/dev/null | sort -V | tail -1 || true)
SERVER="${DIR}llama-server"
[ -n "$DIR" ] && [ -x "$SERVER" ] || { echo "Rode ./install.sh primeiro."; exit 1; }
QUANT=UD-Q4_K_XL; NP=1; EXTRA=(); CARGA=none
CPU_MOE=28; [ "$(uname -s)" = Darwin ] && CPU_MOE=0
CPU_MOE="${QWEN4_CPU_MOE:-$CPU_MOE}"
case "$PERFIL" in
  rapido) ;;
  qualidade) QUANT=UD-Q6_K_XL ;;
  agentes) NP=3; CARGA=mmap; EXTRA+=(--kv-unified) ;;  # mmap: com none, 3 slots estouram a VRAM/GTT
  *) echo "Uso: $0 [rapido|qualidade|agentes] [--imagens]"; exit 2 ;;
esac
if [ "${1:-}" = "--imagens" ]; then
  shift
  [ -f ../models/mmproj-F16.gguf ] || { echo "Rode ../download-models.sh gguf-imagens"; exit 1; }
  EXTRA+=(--mmproj ../models/mmproj-F16.gguf)
fi
MODELO="../models/$QUANT/Qwen4-35B-A3B-$QUANT-00001-of-00002.gguf"
[ -f "$MODELO" ] || { echo "Modelo não encontrado. Rode ../download-models.sh gguf-$PERFIL (o perfil agentes usa gguf-rapido)"; exit 1; }
echo "Perfil $PERFIL ($QUANT). API: http://127.0.0.1:${QWEN4_PORTA:-8000}/v1  (modelo: qwen4)"
# -ncmoe: os experts das primeiras N camadas ficam na RAM, o resto na GPU.
# -ot per_layer_token_embd=CPU + --lazy-mode on: a tabela n-gram (engram) fica fora da GPU e é lida sob demanda.
exec "$SERVER" -m "$MODELO" -a qwen4,qwen4-agentes \
  --host 127.0.0.1 --port "${QWEN4_PORTA:-8000}" \
  -c "${QWEN4_CTX:-262144}" -np "$NP" -fa on -ctk q8_0 -ctv q8_0 \
  -ncmoe "$CPU_MOE" --load-mode "$CARGA" --lazy-mode on -ot per_layer_token_embd=CPU \
  --spec-type draft-mtp --spec-draft-n-max 2 \
  --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0 --jinja \
  ${EXTRA[@]+"${EXTRA[@]}"} "$@"
