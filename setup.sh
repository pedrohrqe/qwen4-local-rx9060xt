#!/usr/bin/env bash
# Assistente interativo: prepara e liga o Qwen4-35B-A3B neste computador. Linux e macOS.
# Uso: ./setup.sh
# Ele confere a máquina, instala o que falta (com a sua confirmação), baixa o modelo,
# liga o servidor e abre a página no navegador. No Windows, use o setup.ps1.
set -euo pipefail
cd "$(dirname "$0")"

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
info() { printf '  %s\n' "$*"; }
fail() { printf '\n\033[31mErro: %s\033[0m\n' "$*" >&2; exit 1; }
# Lê do terminal, mesmo se o script veio por um pipe.
ask()  { local r; read -r -p "$1" r < /dev/tty || true; printf '%s' "$r"; }
# Pergunta de sim ou não: aceita S ou N (Enter = S).
confirm()  {
  local r
  while :; do
    r=$(ask "$1 (S/N) [S]: ")
    case "$r" in ""|[sS]) return 0 ;; [nN]) return 1 ;; *) info "Responda S ou N." ;; esac
  done
}
# menu "título" "opção 1" "opção 2" ...: devolve o número escolhido (1 = padrão)
menu() {
  local title="$1"; shift; local i=1 r o
  say "$title" >&2
  for o in "$@"; do info "$i) $o" >&2; i=$((i + 1)); done
  while :; do
    r=$(ask "  Escolha [1]: "); r="${r:-1}"
    if [[ "$r" =~ ^[0-9]+$ ]] && [ "$r" -ge 1 ] && [ "$r" -le $# ]; then echo "$r"; return; fi
    info "Digite um número de 1 a $#." >&2
  done
}
ask_context() {
  local r
  say "Contexto máximo (memória da conversa, em tokens)" >&2
  info "Menos contexto = mais velocidade no llama.cpp e menos RAM. Exemplos: 32k, 64k, 128k, 256k, 512k, 1m." >&2
  info "O 1m (1.048.576 tokens) só funciona no Radiance." >&2
  while :; do
    r=$(ask "  Contexto [$1]: "); r="${r:-$1}"
    case "$r" in [0-9]*[mM]) r="$(( ${r%[mM]} * 1024 ))k" ;; esac
    if [[ "$r" =~ ^[0-9]+[kK]?$ ]]; then echo "$r"; return; fi
    info "Use um número inteiro, por exemplo 65536 ou 64k." >&2
  done
}
open_url() {
  if   command -v xdg-open > /dev/null 2>&1; then xdg-open "$1" > /dev/null 2>&1 || true
  elif command -v open > /dev/null 2>&1; then open "$1" || true
  else info "Abra no navegador: $1"; fi
}
as_root() { if [ "$(id -u)" = 0 ]; then "$@"; else sudo "$@"; fi; }
install_pkg() {  # instala pacotes com o gerenciador do sistema
  if   command -v apt-get > /dev/null; then as_root apt-get update -qq && as_root apt-get install -y "$@"
  elif command -v dnf > /dev/null; then as_root dnf install -y "$@"
  elif command -v pacman > /dev/null; then as_root pacman -S --needed --noconfirm "$@"
  elif command -v zypper > /dev/null; then as_root zypper install -y "$@"
  elif command -v brew > /dev/null; then brew install "$@"
  else fail "não sei instalar $* neste sistema. Instale e rode ./setup.sh de novo."; fi
}
require() {  # require <comando>...: oferece instalar o que falta
  local missing="" c
  for c in "$@"; do command -v "$c" > /dev/null 2>&1 || missing="$missing $c"; done
  [ -z "$missing" ] && return
  confirm "Faltam os programas:$missing. Instalar agora?" || fail "instale$missing e rode ./setup.sh de novo."
  # shellcheck disable=SC2086
  install_pkg $missing
}

# 1. Máquina
OS=$(uname -s)
say "Qwen4-35B-A3B local: assistente de instalação"
if [ "$OS" = Darwin ]; then
  RAM=$(( $(sysctl -n hw.memsize) / 1073741824 ))
  GPU="Apple $(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo Mac)"
else
  RAM=$(( $(awk '/MemTotal/ {print $2}' /proc/meminfo) / 1048576 ))
  GPU=$( (lspci 2>/dev/null || true) | grep -iE 'vga|3d|display' | sed 's/.*: //' | head -2 | paste -sd ';' -)
fi
DISK=$(df -Pk . | awk 'NR==2 {print int($4 / 1048576)}')
info "Sistema: $OS | RAM: $RAM GB | Disco livre: $DISK GB"
info "Placa de vídeo: ${GPU:-não detectada}"
[ "$RAM" -ge 30 ] || info "Aviso: o modelo pede 32 GB de RAM. Com menos, ele fica lento ou não liga."
[ "$DISK" -ge 45 ] || info "Aviso: o modelo ocupa de 36 a 48 GB. Libere espaço em disco antes de baixar."

# 2. Motor
RDNA4=0
if [ "$OS" = Linux ] && [ -e /dev/kfd ] && printf '%s' "$GPU" | grep -qiE 'Navi 4[48]|RX 90[67]0|R9700|gfx120'; then RDNA4=1; fi
if [ "$RDNA4" = 1 ]; then
  ENGINE=$(menu "Escolha o motor" \
    "Radiance (recomendado para esta placa AMD RDNA4: ~140 tok/s; usa Docker)" \
    "llama.cpp (funciona em qualquer placa; ~40 tok/s nesta placa)")
else
  info "Esta máquina não tem uma placa AMD RDNA4 no Linux. O motor é o llama.cpp."
  ENGINE=2
fi

# 3a. Radiance
if [ "$ENGINE" = 1 ]; then
  require curl jq
  say "Docker"
  if ! command -v docker > /dev/null 2>&1; then
    confirm "O Docker não está instalado. Instalar agora com o script oficial (get.docker.com)?" || fail "instale o Docker e rode ./setup.sh de novo."
    curl -fsSL https://get.docker.com -o /tmp/get-docker.sh
    as_root sh /tmp/get-docker.sh
    rm -f /tmp/get-docker.sh
  fi
  if ! docker info > /dev/null 2>&1; then
    if ! as_root docker info > /dev/null 2>&1; then
      confirm "O serviço do Docker está parado. Ligar agora (e no início do sistema)?" || fail "ligue o Docker e rode ./setup.sh de novo."
      as_root systemctl enable --now docker
    fi
    if ! docker info > /dev/null 2>&1; then
      confirm "Seu usuário não pode usar o Docker. Adicionar $USER ao grupo docker?" || fail "dê ao seu usuário acesso ao Docker e rode ./setup.sh de novo."
      as_root usermod -aG docker "$USER"
      info "Pronto. O assistente reinicia com o grupo novo."
      exec sg docker -c "$(printf '%q' "$PWD/setup.sh")"
    fi
  fi
  info "Docker OK."

  VERSION=$(menu "Escolha a versão do modelo" \
    "Sem censura (padrão, 42,8 GB, ~140 tok/s): remove as recusas do modelo" \
    "Normal, rápida (42,8 GB, ~140 tok/s)" \
    "Normal, qualidade máxima (47,5 GB, ~111 tok/s, precisa de mais RAM)" \
    "Swift sem censura (51 GB, ~24 GB de RAM livre): pensa menos, melhor em código e agentes")
  case "$VERSION" in 1) MODEL=uncensored ;; 2) MODEL=fast ;; 3) MODEL=quality ;; 4) MODEL=swift ;; esac
  OPTS="--model $MODEL"

  USAGE=$(menu "Como você vai usar o modelo?" \
    "Chat no navegador (Open WebUI), com imagens" \
    "Chat no navegador com imagens e voz (Whisper local)" \
    "Só a API, só texto, velocidade máxima (opencode, Claude Code)" \
    "Só a API, com imagens" \
    "Só a API, 3 agentes ao mesmo tempo (orquestrador + 2 subagentes)")
  WEB_UI=0; CTX_DEFAULT=256k
  case "$USAGE" in
    1) WEB_UI=1 ;;
    2) WEB_UI=1; OPTS="$OPTS --audio" ;;
    3) OPTS="$OPTS --api --no-images" ;;
    4) OPTS="$OPTS --api" ;;
    5) OPTS="$OPTS --api --no-images --parallel 3"; CTX_DEFAULT=128k ;;
  esac
  CTX=$(ask_context "$CTX_DEFAULT")

  say "Baixando as imagens do Docker (só na primeira vez)"
  docker pull -q stilldeadcode/radiance:2.10.0  # a mesma versão do start.sh
  [ "$WEB_UI" = 1 ] && docker pull -q ghcr.io/open-webui/open-webui:main
  say "Baixando o modelo (pode demorar; se parar, rode de novo e ele continua)"
  ./download-models.sh "$MODEL"

  say "Ligando o servidor"
  # shellcheck disable=SC2086
  ./start.sh $OPTS --context "$CTX"
  if [ "$WEB_UI" = 1 ]; then
    say "Pronto. Abrindo http://127.0.0.1:3000"
    info "Na primeira vez, crie a conta de administrador na página. Ela fica só neste computador."
    open_url http://127.0.0.1:3000
  else
    say "Pronto. API: http://127.0.0.1:8000/v1  (modelo: qwen4)"
  fi
  info "Velocidade: ./benchmark.sh | Estado: ./status.sh | Desligar: ./stop-all.sh"
  exit 0
fi

# 3b. llama.cpp
require curl
say "llama.cpp"
if ls llamacpp/bin/*/llama-server > /dev/null 2>&1; then
  info "O llama.cpp já está instalado."
else
  ./llamacpp/install.sh
fi

VERSION=$(menu "Escolha a versão do modelo" \
  "Sem censura (padrão, Q4_K_M, 37 GB): remove as recusas do modelo" \
  "Normal, rápida (UD-Q4_K_XL, 36 GB)" \
  "Normal, qualidade (UD-Q6_K_XL, 52 GB, mais lenta)")
case "$VERSION" in 1) MODEL=gguf-uncensored; PROFILE_NAME=uncensored ;; 2) MODEL=gguf-fast; PROFILE_NAME=fast ;; 3) MODEL=gguf-quality; PROFILE_NAME=quality ;; esac
IMAGES_OPT=""
if confirm "Quer enviar imagens para o modelo? (baixa mais 0,9 GB e usa mais memória)"; then IMAGES_OPT="--images"; MODEL="$MODEL gguf-images"; fi
CTX=$(ask_context 64k)

say "Baixando o modelo (pode demorar; se parar, rode de novo e ele continua)"
# shellcheck disable=SC2086
./download-models.sh $MODEL

PORT="${QWEN4_PORT:-8000}"
say "Ligando o servidor. A página http://127.0.0.1:$PORT abre quando o modelo termina de carregar."
info "O servidor fica neste terminal. Para desligar, aperte Ctrl+C."
( for _ in $(seq 1 300); do
    if curl -fs -m 2 "http://127.0.0.1:$PORT/health" > /dev/null 2>&1; then open_url "http://127.0.0.1:$PORT"; exit 0; fi
    sleep 2
  done ) &
# shellcheck disable=SC2086
exec ./llamacpp/start.sh "$PROFILE_NAME" "$CTX" $IMAGES_OPT
