#!/usr/bin/env bash
# Qualidade (IQ5R, ~5 bits, mais fiel ao original): só texto, contexto de 256K, só a API. ~109 tok/s.
# Precisa de ~19 GB de RAM livre.
exec "$(dirname "$0")/../../start.sh" --api --no-images --quality "$@"
