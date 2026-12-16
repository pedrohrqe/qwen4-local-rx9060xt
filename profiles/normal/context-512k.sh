#!/usr/bin/env bash
# Normal (IQ4R sem censura): contexto longo de 512K, só texto, só a API. Cache i8. A velocidade cai quando o contexto enche.
exec "$(dirname "$0")/../../start.sh" --api --no-images --context 512k "$@"
