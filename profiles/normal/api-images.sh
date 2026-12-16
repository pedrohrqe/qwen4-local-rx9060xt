#!/usr/bin/env bash
# Normal (IQ4R sem censura): texto e imagens, contexto de 256K, só a API (opencode, Claude Code). ~135 tok/s.
exec "$(dirname "$0")/../../start.sh" --api "$@"
