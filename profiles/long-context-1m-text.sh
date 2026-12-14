#!/usr/bin/env bash
# Contexto máximo do Qwen4: 1M (1.048.576 tokens), só texto, só a API. Cache i4r (4 bits). Precisa de ~17 GB de RAM livre. A velocidade cai quando o contexto enche.
exec "$(dirname "$0")/../start.sh" --api --no-images --context 1048576 "$@"
