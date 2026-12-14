#!/usr/bin/env bash
# Modelo IQ5R (~5 bits, mais fiel ao original), com imagens, 256K. Precisa de ~21 GB de RAM livre.
exec "$(dirname "$0")/../start.sh" --api --qualidade "$@"
