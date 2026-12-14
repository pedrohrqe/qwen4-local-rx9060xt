#!/usr/bin/env bash
# Modelo sem censura, velocidade máxima: só texto, 256K, só a API.
exec "$(dirname "$0")/../start.sh" --uncensored --api --sem-imagens "$@"
