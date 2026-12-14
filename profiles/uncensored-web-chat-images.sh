#!/usr/bin/env bash
# Modelo sem censura: Open WebUI no navegador, com texto e imagens.
exec "$(dirname "$0")/../start.sh" --uncensored "$@"
