#!/usr/bin/env bash
# Normal (IQ4R sem censura): orquestrador + 2 subagentes (3 pedidos ao mesmo tempo), 128K de contexto para cada um, sem imagens.
# No opencode, use o modelo radiance/qwen4-agentes.
exec "$(dirname "$0")/../../start.sh" --api --no-images --parallel 3 --context 131072 "$@"
