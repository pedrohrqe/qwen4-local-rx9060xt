#!/usr/bin/env bash
# Qualidade (IQ5R, ~5 bits, mais fiel ao original): texto e imagens, contexto de 256K, só a API. ~108 tok/s.
# Precisa de ~21 GB de RAM livre.
exec "$(dirname "$0")/../../start.sh" --api --quality "$@"
