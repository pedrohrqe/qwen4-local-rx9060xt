#!/usr/bin/env bash
# Orquestrador + 2 subagentes (3 pedidos ao mesmo tempo), 128K de contexto para cada um, sem imagens. No opencode, use o modelo radiance/qwen4-agentes.
exec "$(dirname "$0")/../start.sh" --api --sem-imagens --paralelo 3 --contexto 131072 "$@"
