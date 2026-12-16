#!/usr/bin/env bash
# Qualidade (IQ5R, ~5 bits, mais fiel ao original): orquestrador + 2 subagentes, 128K de contexto para cada um, sem imagens.
# No opencode, use o modelo radiance/qwen4-agentes. Precisa de ~19 GB de RAM livre.
exec "$(dirname "$0")/../../start.sh" --api --no-images --parallel 3 --context 131072 --quality "$@"
