# Qwen4 local: configuração, testes e decisões

Este documento descreve a instalação do Qwen4-35B-A3B nesta máquina. Ele registra as escolhas, as medições e as pesquisas de 2026-12-12.
O uso diário está no `README.md`.

## 1. Máquina

| Item | Valor |
|---|---|
| GPU | AMD Radeon RX 9060 XT 16 GB (RDNA4, Navi 44, gfx1200) |
| Memória da GPU | GDDR6, barramento de 128 bits, 320 GB/s, Infinity Cache de 32 MB |
| Link PCIe | 16 GT/s x16 (PCIe 4.0, ~25 GB/s). A placa aceita PCIe 5.0, mas a porta da placa-mãe limita o link. |
| RAM | 30 GB |
| Disco | NVMe (~6 GB/s de leitura, medido na carga do modelo) |
| Sistema | Ubuntu 26.04, kernel 7.0, Docker 29.1. O ROCm não está instalado no sistema. |

## 2. Motor e modelo

- Motor: [Radiance](https://codeberg.org/StillDeadcode/radiance) 2.10.0, imagem Docker `stilldeadcode/radiance:2.10.0`, fixada no `start.sh`. A 2.10.1 não carrega os experts IQR trellis deste modelo (PR #1338 do Radiance). Contra a 2.9.0, o prefill de ~215K tokens subiu de ~4.180 para ~4.900 tok/s, e o decode caiu ~1% (153,6 para 151,9 tok/s, `temperature: 0`, 32 medições por versão). A imagem traz o ROCm e os kernels `gfx12-generic`, que funcionam no gfx1200.
- Modelo padrão: `models/qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad` (42,8 GB), do repositório `davetha/Qwen4-35B-A3B-Uncensored-Radiance-IQ4R-V4-DFlash2`.
  - Base `OpenUncensored/Qwen4-35B-A3B-Uncensored` (técnica abliterated: remove as recusas).
  - Não tem a correção multilíngue.
  - O arquivo foi conferido (tamanho e `rad-info`), mas ainda não foi carregado nem testado.
- Modelo rápido (opcional): `models/qwen4-35b-a3b-iq4r-v4-df2-mlfix.rad` (42,8 GB), do repositório `davetha/Qwen4-35B-A3B-Radiance-IQ4R-V4-DFlash2-MultilingualFix`.
  - MoE com 35B parâmetros, 256 experts, 8 ativos por token (~3B ativos).
  - Quantização IQ4R-V4 (~4 bits).
  - Drafter DFlash2 para decodificação especulativa.
  - Correção multilíngue: um LoRA na camada de saída que reduz caracteres chineses em respostas em outras línguas.
- O Basalt não roda aqui, porque exige uma GPU NVIDIA Blackwell e CUDA 13.

## 3. Arquivos desta pasta

| Arquivo | Função |
|---|---|
| `radiance.yaml` | Configuração base do servidor |
| `profiles/normal/*.sh` | Perfis com o modelo IQ4R sem censura (rápido). A tabela está no `README.md`. |
| `profiles/quality/*.sh` | Perfis com o modelo IQ5R (mais qualidade). A tabela está no `README.md`. |
| `start.sh` | Script base. Gera `cache/profile.yaml` e sobe os contêineres. Opções: `--api`, `--no-images`, `--audio`, `--uncensored`, `--context N`, `--parallel N`, `--quality`, `--low-ram` |
| `stop-all.sh` | Para os dois contêineres e libera a RAM e a VRAM |
| `status.sh` | Mostra o perfil em uso e o uso de memória |
| `benchmark.sh` | Mede a velocidade. Com `--needle`, faz o teste de ~210K tokens |
| `cpu-performance-mode.sh` | Põe a CPU em modo `performance` |
| `claude-local.settings.json` | Configuração do Claude Code para usar o modelo local |
| `models/` | Arquivos `.rad`, os READMEs e as configurações originais dos autores |
| `cache/` | Cache de kernels do Radiance |
| `setup.sh` / `.ps1` | Assistente interativo: confere a máquina, instala o que falta, baixa o modelo, liga o servidor e abre a página |
| `download-models.sh` / `.ps1` | Baixa todos os modelos (`.rad` e GGUF) para `models/` |
| `claude-local` | Liga o Radiance, se for preciso, e abre o Claude Code com o modelo local |
| `examples/opencode.json` | Exemplo de provedor do opencode |
| `llamacpp/` | Caminho multiplataforma com o llama.cpp (macOS, Windows e outras GPUs) |

## 4. Configuração atual (`radiance.yaml`)

| Opção | Valor | Motivo |
|---|---|---|
| `max-model-len` | 262144 | Contexto de 256K |
| `max-num-seqs` | 1 | Um pedido por vez. Com 2, os experts perdem VRAM e a velocidade cai. |
| `kv-cache-dtype` | `i8` | Cache de contexto em 8 bits. Usa 2,81 GiB de VRAM. Perde menos precisão que o `i4r`. |
| `placement` | `expert_tiered` | Os experts mais usados ficam na VRAM, e os outros ficam na RAM fixada (pinned). |
| `host-pool-mib` | 9600 | Pool de RAM para os experts. Com `copyless-residents: false`, ele guarda só os experts que não cabem na VRAM. O `start.sh` calcula o valor de cada perfil (veja a seção 11). |
| `memory.host-mib` | 21504 | Teto de RAM fixada |
| `ngram-placement` | `disk` | A tabela n-gram do Qwen4 (19 GiB) fica no NVMe, para poupar RAM |
| `embedding-placement` | `ram` | O embedding (970 MiB) fica na RAM |
| `num-speculative-tokens` | 3 | O DFlash2 só aceita 1, 3 ou 7. O 3 foi o mais rápido. |
| `draft-window` | `adaptive` | Ajusta o rascunho à taxa de acerto |
| `temp`, `top-p`, `top-k` | 1.0, 0.95, 20 | Os valores do `generation_config` do modelo, para o modo com raciocínio |
| `mm-max-patches` | 4096 ou 0 | Com imagens, até ~1 megapixel por imagem (~1.000 tokens), e a torre de visão usa 852 MiB de VRAM. Os perfis só de texto usam 0. |

Distribuição dos pesos medida no log, com imagens ligadas: VRAM 8,84 GiB, pool de RAM 10,61 GiB, disco 0 B.

## 5. Medições

| Teste | Configuração inicial (KV `i4r`, governor `powersave`) | Configuração atual (KV `i8`, governor `performance`) |
|---|---|---|
| Decode, respostas de 512 tokens | média ~137 tok/s | média ~148 tok/s (111 a 166, 12 medições) |
| Perfil só texto, 256K (12 medições) | — | média ~148 tok/s |
| Perfil com imagens, 256K (12 medições) | — | média ~141 tok/s |
| Perfil só texto, 128K (12 medições) | — | média ~145 tok/s: o contexto menor não ganha velocidade |
| Modelo sem censura, primeiro pedido após a carga | — | ~80 tok/s (uma medição, com o cache frio) |
| Needle em ~210K tokens | recuperado, prefill 4.240 tok/s | recuperado, prefill 4.220 tok/s (215.509 tokens) |
| Decode com 3,48 GiB de experts no disco | ~67 tok/s | — |
| `num-speculative-tokens: 7` | — | média ~144 tok/s |
| `num-speculative-tokens: 2` ou `4` | — | o servidor não inicia (o DFlash2 exige 1, 3 ou 7) |

Uso real no opencode (log do servidor): 100 a 120 tok/s em pedidos com ferramentas e raciocínio.

## 6. Ajustes de qualidade (2026-12-12)

1. A amostragem mudou de `temp 0.7 / top-p 0.8` para `temp 1.0 / top-p 0.95 / top-k 20`. Os valores antigos servem para o modo sem raciocínio. Os novos são os do próprio modelo.
2. O cache de contexto mudou de `i4r` para `i8`. A velocidade não caiu.
3. O governor da CPU mudou de `powersave` para `performance`. Esta mudança se perde quando o PC reinicia. Para repor, rode:
   `pkexec sh -c 'for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do echo performance > "$f"; done'`
4. Não use `reasoning-effort` como padrão no `radiance.yaml`. Ele conflita com `enable_thinking=false`, e o servidor responde HTTP 400.

Os pesos ficaram em IQ4R-V4. Uma quantização maior (IQ5R ou IQ6R) não cabe sem o disco, e o disco corta a velocidade à metade.

## 7. Capacidades do modelo

| Recurso | Situação |
|---|---|
| Texto e chat | Sim |
| Ferramentas (tool calling) | Sim. Testado no opencode. |
| Raciocínio (reasoning) | Sim. Níveis: `none`, `minimal`, `low`, `high`, `xhigh` |
| Imagens | Sim, desde 2026-12-12 (`mm-max-patches: 4096`). Testado pela API e no opencode. |
| Áudio | O modelo não ouve áudio. O perfil com voz usa o Whisper `small` do Open WebUI para transcrever o microfone. A configuração foi conferida, mas a transcrição não foi testada com uma gravação. |
| Vídeo | O servidor aceita vídeo quando as imagens estão ligadas. Não foi testado. |
| Limite de saída | O servidor não limita. O opencode usa 32.768 tokens, e o Claude Code usa 32.000. |

## 8. Integrações

### opencode

- Exemplo em `examples/opencode.json`. Copie o provedor `radiance` para o seu `~/.config/opencode/opencode.json`.
- Provedor `radiance`, modelo `radiance/qwen4`, em `http://127.0.0.1:8000/v1`.
- Contexto de 262.144 tokens, saída de 32.768 tokens, raciocínio `high` por padrão, com as variantes `none`, `low` e `xhigh`.
- Escolha o modelo local com `/models` ou `opencode run -m radiance/qwen4`. O modelo `radiance/qwen4-agentes` é para o perfil de orquestrador + 2 subagentes (128K).

### Claude Code

- Comando: `claude-local` (crie um link em `~/.local/bin` para usá-lo de qualquer pasta). Ele liga o Radiance, se for preciso, e abre o Claude Code com `--settings claude-local.settings.json`.
- O Radiance aceita a API da Anthropic (`/v1/messages`). Isso foi testado com uma chamada direta.
- O comando `claude` normal e o `~/.claude/settings.json` não mudam.
- Uma sessão completa do `claude-local` ainda não foi testada. No teste, o pedido ficou na fila porque o opencode ocupava o servidor.

### Open WebUI

- Endereço `http://127.0.0.1:3000`, contêiner `qwen4-webui`.
- O Open WebUI pode enviar `max_tokens` perto de 254K. Com `max-num-seqs: 1`, uma geração longa bloqueia os outros clientes.

## 9. Pesquisas e conclusões

### Mais velocidade com o Qwen4

- Os números maiores publicados (204 a 240 tok/s) vêm de uma R9700 de 32 GB, onde todos os experts cabem na VRAM. Para esta placa, eles servem só como limite máximo.
- Não foi achado nenhum relato confirmado de 16 GB acima de 137 tok/s. A pesquisa não achou nada no r/LowEndLocalAI.
- A alavanca com mais efeito é a divisão dos experts entre VRAM e RAM. Nenhum expert pode ficar no disco.
- Quantizações menores e poda de experts (REAP) não têm dado confirmado de ganho sem perda de qualidade.
- Não há resultado confirmado de outro motor (llama.cpp Vulkan ou ROCm) mais rápido nesta placa com MoE.

### Modelo maior que 40B a 137 tok/s

- Conclusão: não é viável com 16 GB de VRAM e 30 GB de RAM.
- O SSD lê ~5 a 6 GB/s, contra 320 GB/s da VRAM e ~25 GB/s do PCIe. A especulação deu no máximo 2,3 vezes de ganho com experts fora da VRAM (artigo SpecFit).
- Um modelo de 125B-A6B em IQ3 (~53 GB) daria ~3 tok/s sem especulação.
- O candidato mais próximo é o Flint 40B-A2.5B (21,3 GB em IQ4_XS/IQ3_S). A estimativa é de 80 a 125 tok/s, sem medição. Não há versão `.rad` pronta.
- Para modelos bem maiores com esta velocidade, é preciso mais VRAM (por exemplo, uma placa de 32 GB).

### Modelos para programação nesta faixa

| Modelo | Arquitetura | Código (números do fabricante) | `.rad` pronto |
|---|---|---|---|
| Qwen4-35B-A3B (atual) | MoE 35B-A3B | DeepSWE 61,8 | Sim |
| Ornith 1.5 35B-A3B | MoE 35B-A3B (geometria do Qwen3.6) | SWE-bench Verified 79; DeepSWE 22 | Não |
| KAT-Coder-V2.5-Dev | Ajuste fino do Qwen3.6-35B-A3B | SWE-bench Verified 69,4 | Não |
| North Mini Code 1.0 | MoE 30B-A3B | SWE-bench Verified 67,6 | Não |
| Flint | MoE 40B-A2.5B | SWE-bench Verified 74,2 | Não |
| gpt-oss-20b | MoE 21B-A3.6B | SWE-bench Verified 60,7 | Não |

- Os números vêm dos fabricantes, com ferramentas de teste diferentes, e não são comparáveis entre si.
- Modelos densos de 24 a 27B ficam perto de 20 tok/s nesta placa, porque cada token lê ~15 GB de pesos.
- O `rad-convert` da imagem converte safetensors ou GGUF para `.rad`. O Ornith exige baixar ~70 GB em BF16, e a RAM necessária para a conversão é desconhecida.
- Decisão: manter o Qwen4. Antes de trocar de modelo, compare os dois nas suas próprias tarefas.

### Versões sem censura

- As versões "abliterated", "obliterated" e "uncensored" removem as recusas. Elas não melhoram o código e podem perder um pouco de qualidade.
- Para programar, use o modelo principal.
- Radiance: [qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad](https://huggingface.co/davetha/Qwen4-35B-A3B-Uncensored-Radiance-IQ4R-V4-DFlash2/resolve/main/qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad) (42,8 GB). Baixe com `./download-models.sh uncensored` e ligue com `./profiles/normal/api-text.sh`.
- llama.cpp: [Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf](https://huggingface.co/OpenUncensored/Qwen4-35B-A3B-Uncensored-GGUF/resolve/main/Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf) (36 GB) e a cabeça MTP [mtp-Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf](https://huggingface.co/OpenUncensored/Qwen4-35B-A3B-Uncensored-GGUF/resolve/main/mtp-Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf) (1,3 GB). Baixe com `./download-models.sh gguf-uncensored` e ligue com `./llamacpp/start.sh uncensored`. Este perfil não foi testado.
- Os links diretos da versão normal estão na seção "Modelos" do `README.md`.

## 10. Limites

- Um modelo com 3B parâmetros ativos fica bem abaixo do Opus 5.5. A configuração atual não causa mais perda de qualidade, mas a distância continua grande.
- Em programação, o que mais ajuda é usar o modelo com ferramentas e testes no opencode, com o raciocínio em `high` ou `xhigh`.
- Com o servidor ligado, sobram ~6 GB de RAM livres. Feche programas pesados antes de iniciar.
- Os dois modelos não cabem na RAM ao mesmo tempo. Use um de cada vez.

## 11. RAM cheia (2026-12-14)

O `start.sh` mede a RAM disponível antes de ligar o modelo e ajusta a configuração sozinho:

| RAM disponível | O que acontece | Velocidade medida |
|---|---|---|
| ~15 GB ou mais | Modo normal: todos os experts ficam na VRAM e na RAM | ~145 tok/s |
| ~12,5 GB | Contexto reduzido para 64K, para pôr mais experts na VRAM | ~146 tok/s |
| ~10,5 GB | Contexto de 32K e 0,5 GiB de experts no NVMe | ~124 tok/s |
| ~9,5 GB | Contexto de 32K e 1,4 GiB de experts no NVMe | ~104 tok/s |
| ~8 GB | 6 GiB de experts no NVMe | ~7 tok/s |
| menos de ~6 GB | O script para e pede para fechar programas | — |

- Para forçar o modo de pouca RAM, use `--low-ram`.
- Para limitar a RAM do modelo, use `QWEN4_RAM_MIB=12000 ./profiles/<pasta>/<perfil>.sh`.
- Se você passar `--context N`, o script não reduz o contexto.
- O pool de experts agora usa ~9,6 GB (só texto) ou ~11 GB (com imagens), contra ~16 GB antes. A velocidade não mudou.

## Multiagentes e qualidade máxima (2026-12-14)

### Vários agentes ao mesmo tempo

- `profiles/normal/agents-4.sh`: 4 agentes com 64K de contexto cada.
- `profiles/normal/agents-3.sh`: orquestrador + 2 subagentes com 128K de contexto cada (ver abaixo).
- A opção `--parallel N` divide os 256K de contexto entre N agentes. Assim, o cache de contexto na VRAM fica igual e os experts não vão para o disco.
- Se um agente passa do contexto dele, o servidor recusa o pedido. No opencode, configure o limite de contexto igual ao do perfil (65536 ou 87040).

| Teste | 1 agente | 3 agentes | 4 agentes |
|---|---|---|---|
| Prompt curto, decode por agente | ~125 tok/s | ~78 tok/s | ~72 tok/s |
| Prompt curto, total | ~125 tok/s | ~237 tok/s | ~292 tok/s |
| Agente com ~20K de contexto, turno de 256 tokens | 2,4 s | — | 5,0 s (~205 tok/s no total) |

A opção `checkpoint-draft-window: true` guarda a janela do drafter no cache. Sem ela, o drafter refaz 2048 tokens a cada turno. Com ela, cada turno ficou ~30 % mais rápido.

### Orquestrador + 2 subagentes (perfil recomendado para o opencode)

1. Rode `./profiles/normal/agents-3.sh`.
2. No opencode, escolha o modelo `radiance/qwen4-agentes`. Ele tem o limite de 128K, igual ao do servidor. Os subagentes usam o mesmo modelo.

Teste com o orquestrador com ~87K tokens de contexto e 2 subagentes com ~20K cada, os três ao mesmo tempo:

| Contexto de cada agente | Orquestrador | Subagente 1 | Subagente 2 |
|---|---|---|---|
| 128K (escolhido) | 71 tok/s | 86 tok/s | 58 tok/s |
| 96K | 64 tok/s | 79 tok/s | 82 tok/s |

- Os números são do segundo turno, com o prefixo no cache.
- Enquanto um agente processa um prompt grande pela primeira vez (prefill), os outros caem para ~40–50 tok/s.
- Um contexto somado acima de 256K ocupa mais VRAM. O `start.sh` aumenta o pool de experts na RAM para compensar (~11 KiB por token).
- A opção `flex: {kv: {max-tokens}}` não limita o contexto somado com um modelo só. Com 3 × 256K, 5 GiB de experts foram para o disco e a velocidade caiu para 11–14 tok/s. Não use.

### Qualidade máxima com um agente

- `profiles/quality/api-text.sh` e `profiles/quality/api-images.sh` usam o modelo IQ5R-V4 (StillDeadcode, ~5 bits, 44 GiB).
- Pelos dados do autor, o desvio em relação ao modelo original (KL) cai de 0,0216 (IQ4R) para 0,0150 (IQ5R). Isso mede a fidelidade ao modelo BF16, não a nota em tarefas.
- Medido: ~111 tok/s com contexto curto, 101–128 tok/s com 215K de contexto. O teste needle passou. Não apareceram caracteres chineses em PT-BR, mesmo sem a correção multilíngue.
- RAM: o pool de experts usa ~13,4 GiB (só texto), contra ~9,6 GiB do IQ4R. Com pouca RAM, o `start.sh` reduz o contexto, como nos outros perfis.
- O IQ6R e o IQ8R não cabem bem nos 30 GB de RAM, e o ganho de qualidade sobre o IQ5R é pequeno (KL 0,0139 e 0,0122).
- Para mais qualidade sem perder tok/s, ligue o raciocínio no pedido (`enable_thinking: true`). A resposta demora mais, mas a velocidade de geração não muda.

## Próximos passos

1. Libere ~60 GB de disco (por exemplo, em outra partição).
2. Baixe o IQ6R-L: `StillDeadcode/qwen4-35b-a3b-iqr-v4`, arquivo `qwen4-35b-a3b-iq6r-l-v4-df2.rad` (48,0 GiB, ~51,5 GB).
3. Se o arquivo ficar em outra partição, monte essa pasta no contêiner, ao lado de `models/`.
4. Crie uma opção no `start.sh` para o IQ6R-L, com o pool de experts de ~17 GiB.
5. Meça a velocidade (meta: 70 tok/s ou mais) e o teste needle. Confira se aparecem caracteres chineses em PT-BR.
6. Se passar, use o IQ6R-L no perfil de qualidade máxima no lugar do IQ5R.

Estimativa: ~85–90 tok/s, KL 0,0130 (IQ5R: 0,0150), ~23,5 GB de RAM livre necessários.
