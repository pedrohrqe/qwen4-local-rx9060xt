#!/usr/bin/env bash
# Normal (IQ4R sem censura): Open WebUI no navegador, com texto, imagens e voz (Whisper local).
exec "$(dirname "$0")/../../start.sh" --audio "$@"
