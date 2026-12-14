#!/usr/bin/env bash
# 4 agentes ao mesmo tempo, 64K de contexto para cada um, sem imagens. Só a API.
exec "$(dirname "$0")/../start.sh" --api --sem-imagens --paralelo 4 "$@"
