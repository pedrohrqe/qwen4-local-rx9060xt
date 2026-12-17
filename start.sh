#!/usr/bin/env bash
# Inicia o Radiance (Qwen4) e, se pedido, o Open WebUI.
# Sem opções, num terminal, o script faz perguntas (modelo, uso, imagens, agentes, contexto)
# e mostra o comando para repetir a escolha sem as perguntas.
#
# Opções:
#   --menu           faz as perguntas, mesmo com outras opções
#   --webui          chat no navegador (Open WebUI) sem as perguntas
#   --model M        modelo: uncensored (padrão), swift, fast ou quality
#   --swift          o mesmo que --model swift: Swift IQ6R sem censura, pensa menos, melhor em código e agentes
#   --fast           o mesmo que --model fast: original com correção multilíngue
#   --opencast       liga o plugin OpenCAST; a porta 8081 gera 3 respostas e escolhe a melhor (~10x mais lento)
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
# Aberto por um atalho (sem um shell como pai), o terminal fecha quando o script acaba.
# A pausa deixa ler o endereço da API ou o erro.
if [ -t 0 ] && [ -t 1 ]; then
  case "$(ps -o comm= -p "$PPID" 2>/dev/null)" in
    bash|zsh|fish|sh|dash|claude) ;;
    *) trap 'c=$?; echo; [ "$c" = 0 ] || echo "O script parou com erro (código $c)."; read -rp "Pressione Enter para fechar esta janela. " _ || true; exit "$c"' EXIT ;;
  esac
fi
NET=qwen4-local
# Variáveis opcionais:
#   QWEN4_NAME    nome do contêiner (padrão qwen4-radiance)
#   QWEN4_PORT    porta da API em 127.0.0.1 (padrão 8000)
#   QWEN4_OUT     pasta do profile.yaml gerado (padrão cache/)
NAME="${QWEN4_NAME:-qwen4-radiance}"
PORT="${QWEN4_PORT:-8000}"
OUT="${QWEN4_OUT:-cache}"
# Versão fixa: a 2.10.1 (latest em 2026-12-16) não carrega experts IQR trellis (IQ4R, IQ5R). Veja o PR #1338 do Radiance.
# Para voltar à anterior: RADIANCE_IMAGE=stilldeadcode/radiance:2.9.0 ./start.sh --api --no-images
RADIANCE_IMAGE="${RADIANCE_IMAGE:-stilldeadcode/radiance:2.10.0}"

OPENCAST=0; EXTRA=0; SEQS=1; CTX_SET=0; LOW_RAM=0; API_ONLY=0; IMAGES=1; CTX=262144; AUDIO=0; MODEL=qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad; VARIANT=uncensored
# Arquivo de cada modelo em models/.
model_file() {
  case "$1" in
    uncensored) echo qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad ;;
    swift)      echo swift-qwen4-35b-a3b-uncensored-iq6r-v4-df2.rad ;;
    fast)       echo qwen4-35b-a3b-iq4r-v4-df2-mlfix.rad ;;
    quality)    echo qwen4-35b-a3b-iq5r-v4-df2.rad ;;
    *) echo "Modelo desconhecido: $1 (use uncensored, swift, fast ou quality)" >&2; return 1 ;;
  esac
}
# Um download que não terminou deixa o arquivo .partial.
has_model() { local f; f=$(model_file "$1") && [ -f "models/$f" ] && [ ! -f "models/$f.partial" ]; }
set_model() {
  MODEL=$(model_file "$1") || exit 2
  VARIANT="$1"; EXTRA=0
  case "$1" in
    fast) VARIANT=original ;;
    quality) EXTRA=3800 ;;  # experts IQ5R maiores: ~3,7 GB a mais de RAM
    swift) EXTRA=7800 ;;    # experts IQ6R maiores: ~7,6 GB a mais de RAM (medido)
  esac
}

# Perguntas numeradas. $1 = pergunta, $2 = opção padrão, depois as opções. A resposta fica em OPT.
ask() {
  local q="$1" def="$2" i=1 o; shift 2
  echo; echo "$q"
  for o in "$@"; do echo "  $i) $o"; i=$((i + 1)); done
  while :; do
    read -rp "Escolha [$def]: " OPT
    OPT="${OPT:-$def}"
    [[ "$OPT" =~ ^[0-9]+$ ]] && [ "$OPT" -ge 1 ] && [ "$OPT" -le $# ] && return
    echo "Digite um número de 1 a $#."
  done
}
missing_tag() { has_model "$1" || echo " [não baixado: ./download-models.sh $1]"; }

# Menu interativo. Monta as opções em ARGS.
menu() {
  local m use agents=1 imgdef=2
  ARGS=()
  echo "Qwen4 local. Responda às perguntas. Enter escolhe a opção padrão."
  ask "O que é mais importante?" 1 \
    "Velocidade: modelos IQ4R (~145 tok/s)" \
    "Qualidade: modelo IQ5R, mais fiel ao original (~109 tok/s, ~3,7 GB a mais de RAM)$(missing_tag quality)"
  if [ "$OPT" = 2 ]; then
    m=quality
  else
    ask "Qual modelo?" 1 \
      "Sem censura$(missing_tag uncensored)" \
      "Swift sem censura (IQ6R): pensa menos, melhor em código e agentes, ~7 GB a mais de RAM$(missing_tag swift)" \
      "Original, com correção multilíngue (fast)$(missing_tag fast)"
    m=$(echo uncensored swift fast | cut -d' ' -f"$OPT")
  fi
  has_model "$m" || { echo "O modelo $m não está em models/. Rode ./download-models.sh $m." >&2; exit 1; }
  ARGS+=(--model "$m")

  ask "Como você vai usar?" 1 \
    "Só a API (opencode, Claude Code)" \
    "Chat no navegador (Open WebUI)" \
    "Chat no navegador com voz (Whisper local)"
  use=$OPT
  case "$use" in 1) ARGS+=(--api) ;; 3) ARGS+=(--audio) ;; esac

  [ "$use" != 1 ] && imgdef=1
  ask "Quer enviar imagens ao modelo?" "$imgdef" \
    "Sim (~135 tok/s; a torre de visão usa ~0,85 GiB de VRAM)" \
    "Não, só texto (~145 tok/s)"
  [ "$OPT" = 2 ] && ARGS+=(--no-images)

  if [ "$use" = 1 ]; then
    ask "Quantos pedidos ao mesmo tempo?" 1 \
      "1 agente" \
      "3 agentes: orquestrador + 2 subagentes, 128K cada (no opencode, use radiance/qwen4-agentes)" \
      "4 agentes, 64K cada"
    case "$OPT" in 2) ARGS+=(--parallel 3 --context 128k); agents=3 ;; 3) ARGS+=(--parallel 4); agents=4 ;; esac
  fi

  if [ "$agents" = 1 ]; then
    ask "Qual contexto máximo? Com menos contexto, o servidor usa menos RAM." 1 \
      "256K" "128K" "64K" "32K" "512K, para documentos longos" "1M, cache i4r (precisa de ~17 GB de RAM livre)"
    case "$OPT" in 2) ARGS+=(128k) ;; 3) ARGS+=(64k) ;; 4) ARGS+=(32k) ;; 5) ARGS+=(512k) ;; 6) ARGS+=(1024k) ;; esac
  fi
  echo; echo "Para repetir sem as perguntas: ./start.sh ${ARGS[*]}"; echo
}

if { [ $# -eq 0 ] && [ -t 0 ] && [ -t 1 ]; } || [ "${1:-}" = --menu ]; then
  menu
  set -- "${ARGS[@]}"
fi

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
    --webui) ;;  # Open WebUI sem perguntas (o padrão sem --api)
    --model) set_model "${2:-}"; shift ;;
    --uncensored) set_model uncensored ;;
    --swift) set_model swift ;;
    --fast) set_model fast ;;
    --low-ram) LOW_RAM=1 ;;
    --opencast) OPENCAST=1 ;;
    --parallel) SEQS="$2"; shift ;;
    --quality) set_model quality ;;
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
[ -f "models/$MODEL" ] || { echo "Modelo não encontrado: models/$MODEL. Rode ./download-models.sh (uncensored, swift, fast ou quality)." >&2; exit 1; }

# Gera a configuração do perfil a partir do radiance.yaml.
# Cache de contexto: i8 (~10,7 KiB por token) até 512K no total; acima disso, i4r (~5,4 KiB por token),
# para 1M de contexto caber na VRAM. O i4r perde um pouco mais de precisão no contexto longo.
BASE=radiance.yaml; KVDT=i8; KVKIB=11; KVBASE=11  # KVBASE: KiB por token em i8, usado no pool base
if [ $(( SEQS * CTX )) -gt 524288 ]; then
  KVDT=i4r; KVKIB=6
fi
PATCHES=4096; [ "$IMAGES" = 0 ] && PATCHES=0
mkdir -p "$OUT"
sed -e "s|/models/[^ ]*\.rad|/models/$MODEL|" \
    -e "s|^\( *mm-max-patches:\) *[0-9]*|\1 $PATCHES|" \
    -e "s|^\( *max-model-len:\) *[0-9]*|\1 $CTX|" \
    -e "s|^\( *max-num-seqs:\) *[0-9]*|\1 $SEQS|" \
    -e "s|^\( *kv-cache-dtype:\) *[a-z0-9]*|\1 $KVDT|" \
    -e "s|aliases: \[\"qwen4-agentes\"\]|aliases: [\"qwen4-agentes\", \"qwen4-$VARIANT\"]|" \
    "$BASE" > "$OUT/profile.base.yaml"
PROFILE="$VARIANT img=$IMAGES ctx=$CTX seqs=$SEQS kv=$KVDT ocast=$OPENCAST"


docker network inspect "$NET" > /dev/null 2>&1 || docker network create "$NET" > /dev/null
[ "$NAME" = qwen4-radiance ] && { docker rm -f qwen4-webui > /dev/null 2>&1 || true; }

RUNNING=$(docker inspect -f '{{index .Config.Labels "qwen4.profile"}}' "$NAME" 2>/dev/null || true)
if [ "$(docker inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null)" = "true" ] && [ "$RUNNING" = "$PROFILE" ]; then
  echo "O Radiance já está em execução ($PROFILE)."
else
  docker rm -f "$NAME" > /dev/null 2>&1 || true
  sleep 1

  # Ajuste à RAM disponível (valores em MiB).
  # NEED: pool de experts que deixa 0 B no disco (medido: 9,1 GiB só texto, 10,8 GiB com imagens).
  NEED=9600; [ "$IMAGES" = 1 ] && NEED=11200
  NEED=$(( NEED + EXTRA )) # --quality: experts maiores (IQ5R)
  # Contexto somado acima de 256K: o KV a mais ocupa VRAM, e os experts que saem vão para a RAM (~11 KiB por token).
  # O pool base vale para 256K em i8. O cache que passa disso tira experts da VRAM e aumenta o pool;
  # o cache menor libera VRAM: mais experts ficam na placa e o pool diminui.
  KVTOT=$(( SEQS * CTX ))
  NEED=$(( NEED + (KVTOT * KVKIB - 262144 * KVBASE) / 1024 ))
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
      "$OUT/profile.base.yaml" > "$OUT/profile.yaml"

  # OpenCAST: plugin e vetores em models/ocast/. Medido: 6/6 problemas pela porta 8081, contra 4/6 sem ele.
  OCARGS=()
  if [ "$OPENCAST" = 1 ]; then
    [ -f models/ocast/opencast.so ] && [ -f models/ocast/control-vector.ocast ] || { echo "Faltam os arquivos em models/ocast/." >&2; exit 1; }
    sed -i -e "s|^server:|server:\n  kernels: opencast,libr4d,spechub,libavx,libgeneric,libref,glm,libr3d,libhalo|" \
      -e "s|^models:|plugin-options:\n  opencast:\n    bundle: /ocast/control-vector.ocast\n    profile: quality\n    ttc-port: 8081\n    ttc-host: 0.0.0.0\n    backend: 127.0.0.1:8000\n\nmodels:|" \
      -e "s|^\(    model: /models/.*\)|\1\n    control-vector: on\n    control-vector-file: /ocast/control-vector.shim.gguf|" \
      "$OUT/profile.yaml"
    OCARGS=(-v "$DIR/models/ocast:/ocast:ro" -v "$DIR/models/ocast/opencast.so:/opt/radiance/share/radiance/kernels/opencast.so:ro" -p "127.0.0.1:8081:8081")
  fi

  DISK=0
  if [ "$POOL" -lt "$NEED" ]; then
    # Contexto menor = KV menor na VRAM = mais experts na VRAM e menos na RAM.
    # O KV i8 custa ~11 KiB por token: 128K libera ~1.400 MiB, 64K ~2.100 MiB, 32K ~2.450 MiB.
    DEF=$(( NEED - POOL )); NEWCTX=32768
    F128=1300; F64=2000; F32=2350
    if [ "$DEF" -le "$F128" ]; then NEWCTX=131072; elif [ "$DEF" -le "$F64" ]; then NEWCTX=65536; fi
    [ "$DEF" -gt "$F32" ] && DISK=$(( DEF - F32 ))
    if [ "$CTX_SET" = 0 ] && [ "$NEWCTX" -lt "$CTX" ]; then
      CTX=$NEWCTX
      sed -i "s|^\( *max-model-len:\) *[0-9]*|\1 $CTX|" "$OUT/profile.yaml"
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
  docker run -d --name "$NAME" --network "$NET" --label qwen4.profile="$PROFILE" \
    --device /dev/kfd --device /dev/dri \
    --group-add "$(getent group video | cut -d: -f3)" \
    --group-add "$(getent group render | cut -d: -f3)" \
    --security-opt seccomp=unconfined --ipc host --ulimit memlock=-1 \
    -v "$DIR/models:/models:ro" \
    -v "$DIR/templates:/templates:ro" \
    -v "$(cd "$OUT" && pwd)/profile.yaml:/config/radiance.yaml:ro" \
    -v "$DIR/cache:/cache" -e XDG_CACHE_HOME=/cache \
    -p "127.0.0.1:$PORT:8000" "${OCARGS[@]}" \
    "$RADIANCE_IMAGE" --config /config/radiance.yaml > /dev/null

  echo -n "Carregando o modelo"
  for _ in $(seq 1 180); do
    if curl -fs "http://127.0.0.1:$PORT/v1/models" 2>/dev/null | grep -q qwen4 \
       && curl -fs "http://127.0.0.1:$PORT/health" 2>/dev/null | grep -qiE '"status" *: *"ok"'; then
      break
    fi
    if [ "$(docker inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null)" != "true" ]; then
      echo; echo "O Radiance parou. Veja: docker logs $NAME | tail -50"; exit 1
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
echo "API:        http://127.0.0.1:$PORT/v1  (modelo: qwen4)"
