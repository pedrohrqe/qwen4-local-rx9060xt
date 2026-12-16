#!/usr/bin/env bash
# Normal (IQ4R sem censura): só texto, contexto de 256K, só a API (opencode, Claude Code). ~144 tok/s.
exec "$(dirname "$0")/../../start.sh" --api --no-images "$@"
