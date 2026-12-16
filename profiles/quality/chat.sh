#!/usr/bin/env bash
# Qualidade (IQ5R, ~5 bits, mais fiel ao original): Open WebUI no navegador, com texto e imagens, sem voz.
# Precisa de ~21 GB de RAM livre.
exec "$(dirname "$0")/../../start.sh" --quality "$@"
