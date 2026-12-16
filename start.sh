#!/usr/bin/env bash
# Inicia o Radiance (Qwen4) e, se pedido, o Open WebUI.
# Os scripts profiles/normal/*.sh e profiles/quality/*.sh chamam este arquivo com um perfil pronto.
#
# Opções:
#   --api            só a API (sem Open WebUI)
#   --no-images      só texto: a torre de visão fica fora da VRAM e os experts ganham ~0,85 GiB
#   N ou --context N   contexto máximo em tokens: 4096 a 1048576 (1M), ou com "k" (32k = 32768).
#                    Padrão 262144 (256K). Menos contexto = mais VRAM para os experts = mais velocidade
#                    e menos RAM. Com --parallel, N é o contexto de cada agente.
#   --audio          Open WebUI com voz: microfone transcrito pelo Whisper local (CPU)
#   --uncensored     modelo sem censura (padrão)
#   --parallel N     atende N pedidos ao mesmo tempo (multiagentes); o contexto é dividido entre eles
#   --quality        modelo IQ5R (~5 bits): mais fiel ao original, mais lento e usa ~3,7 GB a mais de RAM
#   --low-ram        força o modo de pouca RAM (o modo também liga sozinho quando falta RAM)
#
# RAM: o start.sh mede a RAM disponível e ajusta o pool de experts a ela.
# Com pouca RAM, ele diminui o contexto (libera VRAM para os experts). Só com muito pouca RAM
# os experts vão para o NVMe, e a velocidade cai.
# O nome na API é sempre "qwen4", então os clientes não mudam.
set -euo pipefail
cd "$(dirname "$0")"
DIR="$PWD"
NET=qwen4-local
# Versão fixa: a 2.10.1 (latest em 2026-12-16) não carrega experts IQR trellis (IQ4R, IQ5R). Veja o PR #1338 do Radiance.
# Para voltar à anterior: RADIANCE_IMAGE=stilldeadcode/radiance:2.9.0 ./profiles/normal/api-text.sh
RADIANCE_IMAGE="${RADIANCE_IMAGE:-stilldeadcode/radiance:2.10.0}"

EXTRA=0; SEQS=1; CTX_SET=0; LOW_RAM=0; API_ONLY=0; IMAGES=1; CTX=262144; AUDIO=0; MODEL=qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad; VARIANT=uncensored
# Aceita 32768, 32k ou 32K. Arredonda para baixo, para um múltiplo de 1024.
parse_ctx() {
  [[ "$1" =~ ^[0-9]+[kK]?$ ]] || { echo "Contexto inválido: $1 (use um número inteiro, por exemplo 32768 ou 32k)" >&2; exit 2; }
  local n="$1"; case "$n" in *[kK]) n=$(( ${n%[kK]} * 1024 )) ;; esac
  if [ "$n" -lt 4096 ] || [ "$n" -gt 1048576 ]; then echo "Contexto fora do limite: $n (use de 4096 a 1048576)" >&2; exit 2; fi
  echo $(( n / 1024 * 1024 ))
}
while [ $# -gt 0 ]; do
  case "$1" in
    --api) API_ONLY=1 ;;
    --no-images) IMAGES=0 ;;
    --context) CTX=$(parse_ctx "${2:-}"); CTX_SET=1; shift ;;
    [0-9]*) CTX=$(parse_ctx "$1"); CTX_SET=1 ;;
    --audio) AUDIO=1 ;;
    --uncensored) MODEL=qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad; VARIANT=uncensored ;;
    --low-ram) LOW_RAM=1 ;;
    --parallel) SEQS="$2"; shift ;;
    --quality) MODEL=qwen4-35b-a3b-iq5r-v4-df2.rad; VARIANT=quality; EXTRA=3800 ;;
    *) echo "Opção desconhecida: $1"; exit 2 ;;
  esac
  shift
done
# Com --parallel, o contexto de 256K é dividido entre as sequências (o KV na VRAM fica igual).
if [ "$SEQS" -gt 1 ] && [ "$CTX_SET" = 0 ]; then CTX=$(( 262144 / SEQS / 1024 * 1024 )); fi
[ "$API_ONLY" = 1 ] && [ "$AUDIO" = 1 ] && { echo "--audio precisa do Open WebUI: não use com --api."; exit 2; }

# O modelo sem censura é opcional: se ele não foi baixado e o fast existe, use o fast.
if [ "$VARIANT" = uncensored ] && [ ! -f "models/$MODEL" ] && [ -f models/qwen4-35b-a3b-iq4r-v4-df2-mlfix.rad ]; then
  MODEL=qwen4-35b-a3b-iq4r-v4-df2-mlfix.rad; VARIANT=original
  echo "O modelo sem censura não está em models/. Uso o modelo fast."
fi
[ -f "models/$MODEL" ] || { echo "Modelo não encontrado: models/$MODEL. Rode ./download-models.sh (fast, quality ou uncensored)." >&2; exit 1; }

# Gera a configuração do perfil a partir do radiance.yaml.
# Cache de contexto: i8 (~10,7 KiB por token) até 512K no total; acima disso, i4r (~5,4 KiB por token),
# para 1M de contexto caber na VRAM. O i4r perde um pouco mais de precisão no contexto longo.
KVDT=i8; KVKIB=11
[ $(( SEQS * CTX )) -gt 524288 ] && { KVDT=i4r; KVKIB=6; }
PATCHES=4096; [ "$IMAGES" = 0 ] && PATCHES=0
mkdir -p cache
sed -e "s|/models/[^ ]*\.rad|/models/$MODEL|" \
    -e "s|^\( *mm-max-patches:\) *[0-9]*|\1 $PATCHES|" \
    -e "s|^\( *max-model-len:\) *[0-9]*|\1 $CTX|" \
    -e "s|^\( *max-num-seqs:\) *[0-9]*|\1 $SEQS|" \
    -e "s|^\( *kv-cache-dtype:\) *[a-z0-9]*|\1 $KVDT|" \
    radiance.yaml > cache/profile.base.yaml
PROFILE="$VARIANT img=$IMAGES ctx=$CTX seqs=$SEQS kv=$KVDT"

docker network inspect "$NET" > /dev/null 2>&1 || docker network create "$NET" > /dev/null
docker rm -f qwen4-webui > /dev/null 2>&1 || true

RUNNING=$(docker inspect -f '{{index .Config.Labels "qwen4.profile"}}' qwen4-radiance 2>/dev/null || true)
if [ "$(docker inspect -f '{{.State.Running}}' qwen4-radiance 2>/dev/null)" = "true" ] && [ "$RUNNING" = "$PROFILE" ]; then
  echo "O Radiance já está em execução ($PROFILE)."
else
  docker rm -f qwen4-radiance > /dev/null 2>&1 || true
  sleep 1

  # Ajuste à RAM disponível (valores em MiB).
  # NEED: pool de experts que deixa 0 B no disco (medido: 9,1 GiB só texto, 10,8 GiB com imagens).
  NEED=9600; [ "$IMAGES" = 1 ] && NEED=11200
  NEED=$(( NEED + EXTRA ))              # --quality: experts maiores (IQ5R)
  # Contexto somado acima de 256K: o KV a mais ocupa VRAM, e os experts que saem vão para a RAM (~11 KiB por token).
  # O pool base vale para 256K em i8. O cache que passa disso tira experts da VRAM e aumenta o pool;
  # o cache menor libera VRAM: mais experts ficam na placa e o pool diminui.
  KVTOT=$(( SEQS * CTX ))
  NEED=$(( NEED + (KVTOT * KVKIB - 262144 * 11) / 1024 ))
  MARGIN=1536                           # o Radiance vê ~0,7 GB a menos que o MemAvailable, e a RAM oscila
  HEADROOM=1536                         # RAM que o Radiance deixa livre para o sistema
  AVAIL=$(awk '/MemAvailable/ {printf "%d", $2/1024}' /proc/meminfo)
  # QWEN4_RAM_MIB limita a RAM que o Radiance pode usar (por exemplo, QWEN4_RAM_MIB=12000).
  if [ -n "${QWEN4_RAM_MIB:-}" ] && [ "$QWEN4_RAM_MIB" -lt "$AVAIL" ]; then AVAIL=$QWEN4_RAM_MIB; fi
  # Fixos: embedding 970 + prefix cache + checkpoints (64 cada) + arenas 200.
  NORMAL_NEED=$(( NEED + 970 + 1024 + 16 * 64 + 200 + HEADROOM + MARGIN ))
  if [ "$LOW_RAM" = 0 ] && [ "$AVAIL" -ge "$NORMAL_NEED" ]; then
    PREFIX=1024; SLOTS=16; POOL=$NEED
    MODE="normal"
  else
    PREFIX=256; SLOTS=4
    POOL=$(( AVAIL - HEADROOM - MARGIN - 970 - PREFIX - SLOTS * 64 - 200 ))
    [ "$POOL" -gt "$NEED" ] && POOL=$NEED
    if [ "$POOL" -lt 1024 ]; then
      echo "Erro: só ${AVAIL} MiB de RAM disponíveis. O modelo precisa de pelo menos ~6 GB livres."
      echo "Feche programas pesados e rode o script de novo."
      exit 1
    fi
    MODE="pouca RAM"
  fi
  sed -e "s|^\( *host-pool-mib:\) *[0-9]*|\1 $POOL|" \
      -e "s|^\( *host-headroom-mib:\) *[0-9]*|\1 $HEADROOM|" \
      -e "s|^\( *prefix-cache-mib:\) *[0-9]*|\1 $PREFIX|" \
      -e "s|^\( *checkpoint-slots:\) *[0-9]*|\1 $SLOTS|" \
      cache/profile.base.yaml > cache/profile.yaml

  DISK=0
  if [ "$POOL" -lt "$NEED" ]; then
    # Contexto menor = KV menor na VRAM = mais experts na VRAM e menos na RAM.
    # O KV i8 custa ~11 KiB por token: 128K libera ~1.400 MiB, 64K ~2.100 MiB, 32K ~2.450 MiB.
    DEF=$(( NEED - POOL )); NEWCTX=32768
    if [ "$DEF" -le 1300 ]; then NEWCTX=131072; elif [ "$DEF" -le 2000 ]; then NEWCTX=65536; fi
    [ "$DEF" -gt 2350 ] && DISK=$(( DEF - 2350 ))
    if [ "$CTX_SET" = 0 ] && [ "$NEWCTX" -lt "$CTX" ]; then
      CTX=$NEWCTX
      sed -i "s|^\( *max-model-len:\) *[0-9]*|\1 $CTX|" cache/profile.yaml
      echo "Contexto reduzido para $CTX tokens, para caber na RAM."
    fi
  fi
  echo "RAM: ${AVAIL} MiB disponíveis. Modo $MODE (pool de experts de ${POOL} MiB)."
  if [ "$DISK" -gt 0 ]; then
    echo "Aviso: ~${DISK} MiB de experts vão ser lidos do NVMe, e a velocidade cai."
    echo "  Medido: 0,5 GiB no disco = ~124 tok/s; 1,4 GiB = ~104 tok/s; 6 GiB = ~7 tok/s."
    echo "  Feche programas pesados para voltar a ~145 tok/s."
  fi

  echo "Perfil: $PROFILE"
  docker run -d --name qwen4-radiance --network "$NET" --label qwen4.profile="$PROFILE" \
    --device /dev/kfd --device /dev/dri \
    --group-add "$(getent group video | cut -d: -f3)" \
    --group-add "$(getent group render | cut -d: -f3)" \
    --security-opt seccomp=unconfined --ipc host --ulimit memlock=-1 \
    -v "$DIR/models:/models:ro" \
    -v "$DIR/templates:/templates:ro" \
    -v "$DIR/cache/profile.yaml:/config/radiance.yaml:ro" \
    -v "$DIR/cache:/cache" -e XDG_CACHE_HOME=/cache \
    -p 127.0.0.1:8000:8000 \
    "$RADIANCE_IMAGE" --config /config/radiance.yaml > /dev/null

  echo -n "Carregando o modelo"
  for _ in $(seq 1 180); do
    if curl -fs http://127.0.0.1:8000/v1/models 2>/dev/null | grep -q qwen4 \
       && curl -fs http://127.0.0.1:8000/health 2>/dev/null | grep -qiE '"status" *: *"ok"'; then
      break
    fi
    if [ "$(docker inspect -f '{{.State.Running}}' qwen4-radiance 2>/dev/null)" != "true" ]; then
      echo; echo "O Radiance parou. Veja: docker logs qwen4-radiance | tail -50"; exit 1
    fi
    echo -n "."; sleep 5
  done
  echo
fi

if [ "$API_ONLY" = 0 ]; then
  docker run -d --name qwen4-webui --network "$NET" \
    -e OPENAI_API_BASE_URL=http://qwen4-radiance:8000/v1 \
    -e OPENAI_API_KEY=local -e ENABLE_OLLAMA_API=false -e WEBUI_AUTH=false \
    -v qwen4-webui:/app/backend/data \
    -p 127.0.0.1:3000:8080 \
    ghcr.io/open-webui/open-webui:main > /dev/null
  echo -n "Abrindo o Open WebUI"
  TOKEN=""
  for _ in $(seq 1 60); do
    TOKEN=$(curl -s -m 5 -X POST http://127.0.0.1:3000/api/v1/auths/signin \
      -H 'Content-Type: application/json' -d '{"email":"","password":""}' 2>/dev/null | jq -r '.token // empty' 2>/dev/null || true)
    [ -n "$TOKEN" ] && break
    echo -n "."; sleep 3
  done
  echo
  if [ -n "$TOKEN" ]; then
    # Áudio: o Qwen4 não ouve áudio. A voz é transcrita pelo Whisper local do Open WebUI.
    # Sem áudio, o Whisper não é carregado (poupa RAM e CPU) e o microfone fica desligado.
    if [ "$AUDIO" = 1 ]; then STT='{"ENGINE":"","WHISPER_MODEL":"small"}'; else STT='{"ENGINE":"openai","OPENAI_API_KEY":""}'; fi
    AUTH="Authorization: Bearer $TOKEN"
    curl -s -m 20 http://127.0.0.1:3000/api/v1/audio/config -H "$AUTH" |
      jq --argjson stt "$STT" '{tts: (.tts + {ENGINE: ""}), stt: (.stt + $stt)}' |
      curl -s -m 600 -X POST http://127.0.0.1:3000/api/v1/audio/config/update \
        -H "$AUTH" -H 'Content-Type: application/json' -d @- > /dev/null || echo "Aviso: não foi possível ajustar o áudio."
    [ "$AUDIO" = 1 ] && echo "Voz: Whisper small (transcrição local). A resposta falada usa a voz do navegador."
  else
    echo "Aviso: o Open WebUI não respondeu; o áudio não foi ajustado."
  fi
  echo "Open WebUI: http://127.0.0.1:3000"
fi
echo "API:        http://127.0.0.1:8000/v1  (modelo: qwen4)"
