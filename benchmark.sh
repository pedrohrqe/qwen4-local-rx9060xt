#!/usr/bin/env bash
# Mede a velocidade do Qwen4 no Radiance: 4 respostas de 512 tokens.
# Uso: ./benchmark.sh            (velocidade)
#      ./benchmark.sh --needle   (também o teste de ~210K tokens, leva ~1 min)
set -euo pipefail
API=http://127.0.0.1:8000/v1/chat/completions
prompts=(
  "Explique em português, em detalhes, como funciona o algoritmo quicksort e a sua complexidade."
  "Escreva em TypeScript um cliente HTTP com retry exponencial e timeout, com comentários em português."
  "Conte em português a história da internet desde a ARPANET até hoje, com datas importantes."
  "Escreva um script Bash que faz backup incremental de uma pasta com rsync e mantém 7 versões."
)
curl -fs "$API" -H 'Content-Type: application/json' \
  -d '{"model":"qwen4","messages":[{"role":"user","content":"oi"}],"max_tokens":16}' > /dev/null
for p in "${prompts[@]}"; do
  jq -n --arg p "$p" '{model:"qwen4",messages:[{role:"user",content:$p}],max_tokens:512,chat_template_kwargs:{enable_thinking:false}}' |
    curl -fs "$API" -H 'Content-Type: application/json' -d @- |
    jq -r '"decode \(.timings.predicted_per_second|floor) tok/s  prefill \(.timings.prompt_per_second|floor) tok/s  tokens \(.usage.completion_tokens)"'
done

if [ "${1:-}" = "--needle" ]; then
  tmp=$(mktemp)
  python3 - "$tmp" <<'PY'
import json, sys
f = ["O relatório trimestral indica crescimento moderado nas vendas regionais.",
     "A equipe de logística revisou as rotas de entrega da semana.",
     "Os sensores da estufa registraram temperatura estável durante a noite.",
     "O comitê aprovou o orçamento para a reforma da biblioteca municipal."]
parts, i = [], 0
while sum(len(p) for p in parts) < 760000:
    parts.append(f"[{i}] {f[i % 4]} Registro número {i*7 % 1000}."); i += 1
parts.insert(len(parts)//2, "NOTA IMPORTANTE: a palavra-código secreta do projeto é JABUTICABA-7319.")
q = " ".join(parts) + "\n\nPergunta: qual é a palavra-código secreta citada no texto? Responda só com ela."
json.dump({"model":"qwen4","max_tokens":32,"chat_template_kwargs":{"enable_thinking":False},
           "messages":[{"role":"user","content":q}]}, open(sys.argv[1], "w"))
PY
  curl -fs -m 1200 "$API" -H 'Content-Type: application/json' -d @"$tmp" |
    jq -r '"needle: \(.choices[0].message.content)  (esperado: JABUTICABA-7319)  prompt \(.usage.prompt_tokens) tokens  prefill \(.timings.prompt_per_second|floor) tok/s"'
  rm -f "$tmp"
fi
