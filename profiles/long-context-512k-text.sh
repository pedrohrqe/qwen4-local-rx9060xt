#!/usr/bin/env bash
# Contexto longo: 512K, só texto, só a API. Cache i8. A velocidade cai quando o contexto enche.
exec "$(dirname "$0")/../start.sh" --api --no-images --context 512k "$@"
