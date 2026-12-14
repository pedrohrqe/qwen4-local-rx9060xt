# Qwen4-35B-A3B local numa RX 9060 XT 16 GB (Radiance)

Scripts e configuração para rodar o **Qwen4-35B-A3B** localmente numa **AMD Radeon RX 9060 XT de 16 GB**, com o motor [Radiance](https://codeberg.org/StillDeadcode/radiance) em Docker.
O resultado é **~145 tok/s com 256K de contexto** numa placa de entrada, com API compatível com a OpenAI e a Anthropic.

Os modelos não estão neste repositório. Baixe-os do Hugging Face com os scripts de download (veja [Modelos](#modelos)).

**Quer que um agente de IA instale para você?** Peça a ele: "Siga o arquivo AGENTS.md deste repositório". O [AGENTS.md](AGENTS.md) tem os passos exatos, com conferências e o que fazer em cada erro.

## Plataformas

| Sistema e GPU | Motor | Onde | Estado |
|---|---|---|---|
| Linux + AMD RDNA4 (RX 9060/9070, R9700) | Radiance em Docker | raiz deste repositório | Testado: ~145 tok/s |
| Windows 11 + AMD RDNA4 | [Brilliance](https://github.com/adamczhang/Brilliance) (Radiance nativo para Windows) | [seção Windows](#windows--amd-rdna4-brilliance) | Não testado por mim |
| macOS (Apple Silicon), Windows ou Linux com NVIDIA, Intel ou outra AMD | llama.cpp | [`llamacpp/`](#macos-windows-e-outras-gpus-llamacpp) | Testado só no Linux (Vulkan): ~35–44 tok/s |

O Radiance é muito mais rápido nesta placa: tem kernels próprios para RDNA4, a quantização IQ4R e o drafter DFlash2. Se você tem uma placa RDNA4, use o Radiance (Linux) ou o Brilliance (Windows).

## Resultados

| Perfil | Modelo | Contexto | Velocidade medida (decode) |
|---|---|---|---|
| Rápido | IQ4R-V4 (~4 bits) | 256K | ~145 tok/s |
| Qualidade máxima | IQ5R-V4 (~5 bits) | 256K | ~111 tok/s (101–128 com 215K de contexto) |
| Orquestrador + 2 subagentes | IQ4R-V4 | 128K cada | 58–86 tok/s por agente, os três ao mesmo tempo |
| 4 agentes | IQ4R-V4 | 64K cada | ~72 tok/s por agente, ~292 tok/s no total |

- Teste needle: o modelo recuperou uma palavra-código num prompt de 215K tokens (prefill de ~3.900 tok/s).
- Respostas de 512 tokens, raciocínio desligado, média de 12 medições. Script: `./medir-velocidade.sh`.

## Máquina testada

| Item | Valor |
|---|---|
| GPU | AMD Radeon RX 9060 XT 16 GB (RDNA4, gfx1200, 320 GB/s), PCIe 4.0 x16 |
| RAM | 30 GB |
| Disco | NVMe (~6 GB/s) |
| Sistema | Ubuntu 26.04, kernel 7.0, Docker 29. O ROCm não precisa estar instalado: a imagem do Radiance traz o ROCm. |

Outras placas RDNA4 (RX 9070, RX 9070 XT, R9700) devem funcionar. Com mais VRAM, os valores de `host-pool-mib` mudam.

## Como funciona

O Qwen4-35B-A3B é um modelo MoE: 35B parâmetros no total, mas só ~3B ativos por token. Os pesos (~21 GiB sem a tabela n-gram) não cabem em 16 GB de VRAM. As otimizações principais são:

1. **Experts divididos entre VRAM e RAM** (`placement: expert_tiered`). Os experts mais usados ficam na VRAM, e os outros ficam na RAM fixada (pinned). Nenhum expert pode ficar no disco: com 6 GiB no disco, a velocidade cai para ~7 tok/s.
2. **Pool de RAM do tamanho exato** (`host-pool-mib: 9600`, `copyless-residents: false`). Isso guarda só os experts que não cabem na VRAM, sem uma cópia completa. Resultado: ~6 GB de RAM a menos, com a mesma velocidade.
3. **Tabela n-gram no NVMe** (`ngram-placement: disk`): os 19 GiB dessa tabela não ocupam RAM.
4. **Decodificação especulativa com DFlash2** (`num-speculative-tokens: 3`, `draft-window: adaptive`). O DFlash2 só aceita 1, 3 ou 7, e o 3 foi o mais rápido.
5. **Cache de contexto em 8 bits** (`kv-cache-dtype: i8`): 256K de contexto em 2,81 GiB de VRAM.
6. **Ajuste automático à RAM livre**: o `start.sh` mede a RAM e, se ela falta, reduz o contexto antes de mandar experts para o disco. Uma VRAM livre de KV recebe mais experts.
7. **Perfis só de texto** (`mm-max-patches: 0`): a torre de visão sai da VRAM, e os experts ganham ~0,85 GiB.
8. **Multiagentes**: `--paralelo N` divide os 256K de contexto entre N agentes, para manter o mesmo cache na VRAM. `checkpoint-draft-window: true` deixa cada turno de agente ~30 % mais rápido.
9. **CPU em modo `performance`** (`./cpu-modo-performance.sh`).

Os detalhes, as medições e as pesquisas estão em [DOCUMENTACAO.md](DOCUMENTACAO.md).

## Requisitos (Linux + AMD)

- Linux com Docker, e o usuário no grupo `docker`.
- GPU AMD RDNA4 com `/dev/kfd` e `/dev/dri`.
- ~16 GB de RAM livre para o perfil rápido, ~20 GB para o perfil de qualidade.
- `curl` e `jq`.
- Para baixar os modelos: [`uv`](https://docs.astral.sh/uv/) ou o `huggingface_hub` (`hf`).
- Disco: ~44 GB para cada modelo.

## Modelos

| Perfil | Arquivo | Tamanho | Download |
|---|---|---|---|
| Rápido (padrão) | `qwen4-35b-a3b-iq4r-v4-df2-mlfix.rad` | 42,8 GB | [davetha/Qwen4-35B-A3B-Radiance-IQ4R-V4-DFlash2-MultilingualFix](https://huggingface.co/davetha/Qwen4-35B-A3B-Radiance-IQ4R-V4-DFlash2-MultilingualFix) |
| Qualidade máxima | `qwen4-35b-a3b-iq5r-v4-df2.rad` | 47,5 GB | [StillDeadcode/qwen4-35b-a3b-iqr-v4](https://huggingface.co/StillDeadcode/qwen4-35b-a3b-iqr-v4) |
| Sem censura (opcional) | `qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad` | 42,8 GB | [davetha/Qwen4-35B-A3B-Uncensored-Radiance-IQ4R-V4-DFlash2](https://huggingface.co/davetha/Qwen4-35B-A3B-Uncensored-Radiance-IQ4R-V4-DFlash2) |

```bash
./baixar-modelos.sh rapido        # ou: qualidade | sem-censura | todos
```

O script põe os arquivos em `models/`.

## Início rápido

```bash
git clone https://github.com/pedrohrqe/qwen4-local-rx9060xt.git
cd qwen4-local-rx9060xt
./baixar-modelos.sh rapido
./ligar-velocidade-maxima-so-texto-256k.sh
./medir-velocidade.sh
```

- API: `http://127.0.0.1:8000/v1` (OpenAI) e `http://127.0.0.1:8000/v1/messages` (Anthropic). O nome do modelo é `qwen4`. Qualquer API key funciona.
- Open WebUI (perfis de chat): `http://127.0.0.1:3000`.
- Para desligar o raciocínio num pedido, envie `"chat_template_kwargs": {"enable_thinking": false}`.
- A primeira carga demora mais, porque o Radiance compila os kernels em `cache/`.

## Perfis

Rode um script por vez. Cada script troca o perfil anterior.

| Script | Modelo | Imagens | Contexto | Velocidade medida |
|---|---|---|---|---|
| `ligar-velocidade-maxima-so-texto-256k.sh` | IQ4R | não | 256K | ~145 tok/s |
| `ligar-com-imagens-256k.sh` | IQ4R | sim | 256K | ~141 tok/s |
| `ligar-qualidade-maxima-so-texto-256k.sh` | IQ5R | não | 256K | ~111 tok/s |
| `ligar-qualidade-maxima-com-imagens-256k.sh` | IQ5R | sim | 256K | não medida |
| `ligar-orquestrador-e-2-subagentes-128k-cada-so-texto.sh` | IQ4R | não | 3 × 128K | 58–86 tok/s por agente |
| `ligar-4-agentes-simultaneos-64k-cada-so-texto.sh` | IQ4R | não | 4 × 64K | ~72 tok/s por agente |
| `ligar-chat-no-navegador-com-imagens.sh` | IQ4R + Open WebUI | sim | 256K | ~141 tok/s |
| `ligar-chat-no-navegador-com-imagens-e-voz.sh` | IQ4R + Open WebUI + Whisper | sim | 256K | ~141 tok/s |
| `ligar-sem-censura-velocidade-maxima-so-texto-256k.sh` | sem censura | não | 256K | não medida |
| `ligar-sem-censura-chat-no-navegador-com-imagens.sh` | sem censura + Open WebUI | sim | 256K | não medida |

Opções do `start.sh` (os scripts acima usam estas opções):

| Opção | Função |
|---|---|
| `--api` | Só a API, sem o Open WebUI |
| `--sem-imagens` | Só texto. Libera ~0,85 GiB de VRAM para os experts. |
| `--contexto N` | Contexto máximo em tokens (padrão 262144) |
| `--paralelo N` | N pedidos ao mesmo tempo. O contexto de 256K é dividido entre eles. |
| `--qualidade` | Modelo IQ5R |
| `--uncensored` | Modelo sem censura |
| `--audio` | Open WebUI com transcrição do microfone (Whisper `small`, CPU) |
| `--pouca-ram` | Força o modo de pouca RAM |

## Outros scripts

| Script | Função |
|---|---|
| `desligar-tudo.sh` | Para os contêineres e libera a RAM e a VRAM |
| `ver-status.sh` | Mostra o perfil em uso, a VRAM, a RAM e os últimos pedidos |
| `medir-velocidade.sh` | Mede a velocidade. Com `--needle`, faz o teste de ~210K tokens. |
| `cpu-modo-performance.sh` | Põe a CPU em modo `performance` (pede a senha com `pkexec`) |
| `baixar-modelos.sh` | Baixa os modelos do Hugging Face |
| `claude-local` | Abre o Claude Code com o modelo local |

## RAM cheia

O `start.sh` mede a RAM disponível antes de ligar o modelo e ajusta a configuração:

| RAM disponível | O que acontece | Velocidade medida |
|---|---|---|
| ~16 GB ou mais | Modo normal | ~145 tok/s |
| ~12,5 GB | Contexto reduzido para 64K | ~146 tok/s |
| ~10,5 GB | Contexto de 32K e 0,5 GiB de experts no NVMe | ~124 tok/s |
| ~9,5 GB | Contexto de 32K e 1,4 GiB de experts no NVMe | ~104 tok/s |
| ~8 GB | 6 GiB de experts no NVMe | ~7 tok/s |
| menos de ~6 GB | O script para e pede para fechar programas | — |

- Para limitar a RAM do modelo, use `QWEN4_RAM_MIB=12000 ./ligar-...sh`.
- Se você passa `--contexto N`, o script não reduz o contexto.

## Windows + AMD RDNA4 (Brilliance)

O [Brilliance](https://github.com/adamczhang/Brilliance) é o Radiance compilado para Windows 11, sem WSL e sem Docker. Ele usa o mesmo arquivo `.rad` do perfil rápido. O suporte à RX 9060 e à RX 9070 está em *Preview* (testado pela comunidade, não pelos autores). Eu não testei.

1. Baixe o `.zip` do último release em [github.com/adamczhang/Brilliance/releases](https://github.com/adamczhang/Brilliance/releases).
2. Siga a instalação do README do Brilliance.
3. Baixe o modelo [davetha/Qwen4-35B-A3B-Radiance-IQ4R-V4-DFlash2](https://huggingface.co/davetha/Qwen4-35B-A3B-Radiance-IQ4R-V4-DFlash2).
4. Use o perfil `qwen4-35b-1card-16g` numa placa de 16 GB. Ele pede um PC com 32 GB de RAM ou mais.

O repositório antigo no Codeberg (`Dad_Vibes/Brilliance`) está arquivado. Use o do GitHub.

## macOS, Windows e outras GPUs (llama.cpp)

A pasta `llamacpp/` roda o mesmo modelo em GGUF ([unsloth/Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF)) com o [llama.cpp](https://github.com/ggml-org/llama.cpp) oficial. Os scripts baixam o binário pronto para a pasta do projeto e não instalam nada no sistema.

| Passo | Linux e macOS | Windows (PowerShell) |
|---|---|---|
| 1. Baixar o llama.cpp | `./instalar.sh` | `.\instalar.ps1` |
| 2. Baixar o modelo | `./baixar-modelo.sh rapido` | `.\baixar-modelo.ps1 rapido` |
| 3. Ligar | `./ligar.sh rapido` | `.\ligar.ps1 rapido` |

- O `instalar` escolhe o binário: Metal no Mac, CUDA se existe `nvidia-smi`, e Vulkan nos outros casos. Para escolher, use `./instalar.sh rocm` ou `.\instalar.ps1 -Backend cpu`, por exemplo.
- Se o Windows bloqueia o script, rode `Set-ExecutionPolicy -Scope Process Bypass` antes, na mesma janela.
- A API fica em `http://127.0.0.1:8000/v1`, com o modelo `qwen4`. As integrações abaixo funcionam igual.

| Perfil | Quantização | Download | Uso |
|---|---|---|---|
| `rapido` | UD-Q4_K_XL | ~36 GB | 1 agente, 256K. Medido: ~36 tok/s |
| `qualidade` | UD-Q6_K_XL | ~52 GB | 1 agente, 256K. Não testado |
| `agentes` | UD-Q4_K_XL | o mesmo do `rapido` | 3 agentes que dividem 256K. Medido: ~20 tok/s por agente, ~59 no total |
| `imagens` | projetor de visão `mmproj-F16` | ~0,9 GB | adicione `--imagens` (ou `-Imagens`) ao `ligar`. Não testado |

Os experts das primeiras `QWEN4_CPU_MOE` camadas ficam na RAM. O padrão é 28 para uma GPU de 16 GB e 0 no Mac, que tem memória unificada. Com uma GPU de 24 GB, use `QWEN4_CPU_MOE=8`. Se a VRAM acaba, aumente o valor.

Medição nesta máquina (Vulkan, b13267, UD-Q4_K_XL, MTP com 2 tokens): ~35 tok/s com 256K e até ~44 tok/s com 32K. A Unsloth mede ~91 tok/s num Mac M5 Max e ~175 tok/s numa RTX 5090. Não testei no Mac nem no Windows.

## Integrações

### opencode

Copie o bloco `provider.radiance` de [exemplos/opencode.json](exemplos/opencode.json) para o `~/.config/opencode/opencode.json`.

- `radiance/qwen4`: perfis de um agente (256K).
- `radiance/qwen4-agentes`: perfil de orquestrador + 2 subagentes (limite de 128K, igual ao do servidor). Os subagentes usam o mesmo modelo.

### Claude Code

1. Crie o link: `ln -s "$PWD/claude-local" ~/.local/bin/claude-local`.
2. Rode `claude-local`. Ele liga o Radiance, se for preciso, e abre o Claude Code com `claude-local.settings.json`.

O comando `claude` normal não muda.

## Qualidade das quantizações

Dados do autor (StillDeadcode), com o KL em relação ao modelo BF16. Um KL menor significa mais fidelidade ao original, não uma nota de tarefas.

| Quantização | Tamanho | KL médio | RAM livre necessária aqui | Velocidade aqui |
|---|---|---|---|---|
| IQ4R-V4 | 40,5 GiB | 0,0216 | ~16 GB | ~145 tok/s (medido) |
| IQ5R-V4 | 44,3 GiB | 0,0150 | ~20 GB | ~111 tok/s (medido) |
| IQ6R-L-V4 | 48,0 GiB | 0,0130 | ~23,5 GB | ~85–90 tok/s (estimado) |
| IQ8R-V4 | 54,5 GiB | 0,0122 | ~30 GB (não cabe) | — |

Com 30 GB de RAM, o limite prático é o IQ6R-L. Acima dele, os experts vão para o disco e a velocidade cai.

## Limitações

- Uma geração longa bloqueia os outros clientes nos perfis de um agente (`max-num-seqs: 1`).
- O modelo não ouve áudio. O perfil com voz transcreve o microfone com o Whisper do Open WebUI.
- Nenhum motor testado ou pesquisado chega a ~100 tok/s com modelos de 50B ou mais nesta placa. Os detalhes estão em [DOCUMENTACAO.md](DOCUMENTACAO.md).

## Créditos

- [Radiance](https://codeberg.org/StillDeadcode/radiance), de StillDeadcode: o motor de inferência para RDNA4.
- [Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B), da equipe Qwen.
- Quantizações: [davetha](https://huggingface.co/davetha) e [StillDeadcode](https://huggingface.co/StillDeadcode).
- Drafter [DFlash2](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2), da RadixArk.
- [Brilliance](https://github.com/adamczhang/Brilliance), de Adam Zhang: o Radiance para Windows.
- [llama.cpp](https://github.com/ggml-org/llama.cpp) e os GGUF da [Unsloth](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF).
- [Multilingual-Fix LoRA](https://huggingface.co/LPFchan/Qwen4-35B-A3B-Multilingual-Fix-LoRA), de LPFchan.

Os modelos têm as licenças dos seus autores.
