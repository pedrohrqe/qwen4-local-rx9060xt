#!/usr/bin/env bash
# Modelo IQ5R (~5 bits, mais fiel ao original), sem imagens, 256K. ~111 tok/s. Precisa de ~19 GB de RAM livre.
exec "$(dirname "$0")/../start.sh" --api --sem-imagens --qualidade "$@"
