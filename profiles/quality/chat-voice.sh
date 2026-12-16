#!/usr/bin/env bash
# Qualidade (IQ5R, ~5 bits, mais fiel ao original): Open WebUI no navegador, com texto, imagens e voz (Whisper local).
# Precisa de ~21 GB de RAM livre, mais a RAM do Whisper.
exec "$(dirname "$0")/../../start.sh" --audio --quality "$@"
