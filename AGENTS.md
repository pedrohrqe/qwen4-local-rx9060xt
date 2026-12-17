# Guia para agentes: instalar e ligar o Qwen4 local

Este guia é para um agente de IA que instala o projeto para um usuário. Siga os passos na ordem. Não pule passos. Não mude arquivos do projeto.

## Regras

1. Rode um comando de cada vez e leia o resultado.
2. Se um comando falha, pare. Mostre ao usuário o comando e as últimas 20 linhas da saída.
3. Não use `sudo` sem a permissão do usuário.
4. Não instale programas sem a permissão do usuário. Mostre a lista antes.
5. Não apague a pasta `models/`. Todos os modelos ficam nela e têm dezenas de GB.
6. Os downloads demoram de 10 a 60 minutos. Não interrompa um download. Se ele cai, rode o mesmo comando de novo: ele continua de onde parou.

## Passo 1: descubra o sistema e a GPU

Rode o comando do sistema do usuário.

| Sistema | Comando |
|---|---|
| Linux | `uname -s; lspci \| grep -iE 'vga\|3d\|display'` |
| macOS | `uname -s; uname -m` |
| Windows (PowerShell) | `Get-CimInstance Win32_VideoController \| Select-Object Name` |

Escolha o caminho com esta tabela. Use a primeira linha que combina.

| Sistema | GPU | Caminho |
|---|---|---|
| Linux | AMD RX 9060, RX 9070, R9700 (nomes "Navi 44" ou "Navi 48") | **A** (Radiance) |
| Windows | AMD RX 9060, RX 9070, R9700 | **B** (Brilliance) |
| macOS | Apple M1 ou mais novo (`uname -m` mostra `arm64`) | **C** (llama.cpp) |
| Linux ou Windows | qualquer outra GPU (NVIDIA, Intel, outra AMD) | **C** (llama.cpp) |
| macOS | Intel (`uname -m` mostra `x86_64`) | Pare. Diga ao usuário que não há suporte. |

## Passo 2: confira a memória e o disco

| Caminho | RAM livre mínima | Disco livre mínimo |
|---|---|---|
| A | 16 GB | 50 GB |
| B | 32 GB de RAM total | 50 GB |
| C | 32 GB de RAM total (no Mac, memória unificada) | 40 GB |

- Linux: `free -g` (coluna "disponível" ou "available") e `df -h .`.
- macOS: `sysctl -n hw.memsize` (em bytes) e `df -h .`.
- Windows: `Get-CimInstance Win32_ComputerSystem \| Select-Object TotalPhysicalMemory` e `Get-PSDrive C`.

Se falta memória ou disco, pare e diga ao usuário quanto falta.

## Passo 3: baixe o projeto

```bash
git clone https://github.com/pedrohrqe/qwen4-local-rx9060xt.git
cd qwen4-local-rx9060xt
```

Se o `git` não existe, peça ao usuário para instalá-lo.

O projeto tem um assistente interativo para pessoas: `./setup.sh` (Linux e macOS) e `.\setup.ps1` (Windows). Ele faz perguntas no terminal. Como agente, não use o assistente. Siga os passos abaixo.

## Links diretos dos modelos

Use o script `download-models`. Se o script falha, baixe o arquivo pelo link direto e salve-o em `models/`.

| Motor | Versão | Nome no script | Link direto |
|---|---|---|---|
| Radiance ou Brilliance | Normal | `fast` | https://huggingface.co/davetha/Qwen4-35B-A3B-Radiance-IQ4R-V4-DFlash2-MultilingualFix/resolve/main/qwen4-35b-a3b-iq4r-v4-df2-mlfix.rad |
| Radiance ou Brilliance | Sem censura (padrão) | `uncensored` | https://huggingface.co/davetha/Qwen4-35B-A3B-Uncensored-Radiance-IQ4R-V4-DFlash2/resolve/main/qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad |
| Radiance ou Brilliance | Swift sem censura, IQ6R (pensa menos, melhor em código) | `swift` | https://huggingface.co/davetha/Swift-Qwen4-35B-A3B-Uncensored-Radiance-IQ6R-V4-DFlash2/resolve/main/swift-qwen4-35b-a3b-uncensored-iq6r-v4-df2.rad |
| llama.cpp | Normal | `gguf-fast` | https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/resolve/main/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf e https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/resolve/main/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00002-of-00002.gguf (salve em `models/UD-Q4_K_XL/`) |
| llama.cpp | Sem censura | `gguf-uncensored` | https://huggingface.co/OpenUncensored/Qwen4-35B-A3B-Uncensored-GGUF/resolve/main/Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf e https://huggingface.co/OpenUncensored/Qwen4-35B-A3B-Uncensored-GGUF/resolve/main/mtp-Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf |

O modelo padrão é o sem censura. Use a versão rápida (`fast`) somente se o usuário pedir.

## Caminho A: Linux + AMD RDNA4 (Radiance)

1. Confira o Docker: `docker run --rm hello-world`. Se falha, pare e peça ao usuário para instalar o Docker e entrar no grupo `docker`.
2. Confira a GPU: `ls /dev/kfd /dev/dri/renderD128`. Os dois arquivos devem existir.
3. Confira as ferramentas: `command -v curl jq`. As duas devem existir.
4. Baixe o modelo (~43 GB) para `models/`: `./download-models.sh uncensored`. Para a versão rápida, use `./download-models.sh fast`.
5. Ligue o servidor: `./start.sh --api --no-images`. O modelo padrão é o sem censura. Se ele não foi baixado, o script usa o modelo `fast`. A primeira vez demora alguns minutos. Para mais qualidade, baixe o modelo com `./download-models.sh quality` e use `./start.sh --api --no-images --quality`.
6. Vá para "Verificação".

Sem opções, o `start.sh` faz perguntas no terminal. Como agente, sempre passe as opções. As opções estão na seção "Como ligar" do `README.md`. Para parar tudo: `./stop-all.sh`.

## Caminho B: Windows + AMD RDNA4 (Brilliance)

Este caminho usa outro projeto. Ele não foi testado aqui.

1. Abra https://github.com/adamczhang/Brilliance/releases e baixe o arquivo `.zip` do release mais novo.
2. Siga a seção "Installation" do README do Brilliance.
3. Baixe o modelo pelo link direto da seção "Links diretos dos modelos" (Radiance ou Brilliance).
4. Use o perfil `qwen4-35b-1card-16g` se a placa tem 16 GB.
5. Vá para "Verificação" e use a porta que o Brilliance mostra.

## Caminho C: llama.cpp (macOS, Windows, Linux sem RDNA4)

Rode os comandos na pasta principal do projeto.

| Passo | Linux e macOS | Windows (PowerShell) |
|---|---|---|
| 1. Baixar o llama.cpp | `./llamacpp/install.sh` | `.\llamacpp\install.ps1` |
| 2. Baixar o modelo (~36 GB) para `models/` | `./download-models.sh gguf-fast` | `.\download-models.ps1 gguf-fast` |
| 3. Ligar o servidor | `./llamacpp/start.sh fast` | `.\llamacpp\start.ps1 fast` |

Para a versão sem censura, use `gguf-uncensored` no passo 2 e `uncensored` no passo 3.

- Windows: se aparece um erro de "execution policy", rode `Set-ExecutionPolicy -Scope Process Bypass` na mesma janela e repita o passo.
- O passo 1 mostra a lista de GPUs no fim. Se a lista não mostra a GPU, rode `./llamacpp/install.sh vulkan` (ou `.\llamacpp\install.ps1 -Backend vulkan`).
- O servidor fica aberto no terminal. Não feche o terminal. Use outro terminal para a verificação.

Se o servidor para com "device lost", "out of memory" ou "Not enough memory", aumente o número de camadas na RAM e ligue de novo:

| Sistema | Comando |
|---|---|
| Linux e macOS | `QWEN4_CPU_MOE=34 ./llamacpp/start.sh fast` |
| Windows | `$env:QWEN4_CPU_MOE=34; .\llamacpp\start.ps1 fast` |

Se falha de novo, use 40. Se falha com 40, pare e mostre o erro ao usuário.

## Verificação

Espere o servidor ligar. Depois rode:

```bash
curl -s http://127.0.0.1:8000/health
```

No Windows, use `curl.exe` em vez de `curl`. A resposta deve ter `ok`. Se não tem, espere 30 segundos e tente de novo, até 10 vezes.

Faça um pedido de teste:

```bash
curl -s http://127.0.0.1:8000/v1/chat/completions -H 'Content-Type: application/json' -d '{"model":"qwen4","messages":[{"role":"user","content":"Diga oi em português."}],"max_tokens":50}'
```

A resposta deve ter um campo `"content"` com texto. Se sim, a instalação está completa.

## Diga ao usuário

Quando terminar, diga ao usuário:

- o caminho usado (A, B ou C);
- o endereço da API: `http://127.0.0.1:8000/v1`;
- o nome do modelo: `qwen4`;
- o comando para ligar o servidor de novo;
- que qualquer API key funciona (por exemplo, `local`).

Para usar o modelo no opencode ou no Claude Code, veja a seção "Integrações" do `README.md`.
