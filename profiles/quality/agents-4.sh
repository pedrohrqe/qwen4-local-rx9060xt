#!/usr/bin/env bash
# Qualidade (IQ5R, ~5 bits, mais fiel ao original): 4 agentes ao mesmo tempo, 64K de contexto para cada um, sem imagens.
# Só a API. Precisa de ~19 GB de RAM livre.
exec "$(dirname "$0")/../../start.sh" --api --no-images --parallel 4 --quality "$@"
