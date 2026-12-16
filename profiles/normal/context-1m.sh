#!/usr/bin/env bash
# Normal (IQ4R sem censura): contexto máximo de 1M (1.048.576 tokens), só texto, só a API. Cache i4r (4 bits).
# Precisa de ~17 GB de RAM livre. A velocidade cai quando o contexto enche.
exec "$(dirname "$0")/../../start.sh" --api --no-images --context 1048576 "$@"
