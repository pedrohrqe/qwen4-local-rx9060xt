#!/usr/bin/env bash
# Velocidade máxima: texto e imagens, contexto de 256K, só a API (opencode, Claude Code).
exec "$(dirname "$0")/../start.sh" --api "$@"