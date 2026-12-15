# Liga o Qwen4 com o llama.cpp (Windows). Para com Ctrl+C.
# Uso: .\start.ps1 [uncensored|fast|quality|agents] [contexto] [-Images] [-Extra '--port','8080']
#   contexto   número inteiro ou com "k" (32k = 32768). Padrão 262144 (256K).
#              Menos contexto = mais camadas na GPU = mais velocidade.
#   fast       UD-Q4_K_XL, 1 agente, 256K de contexto
#   quality    UD-Q6_K_XL, 1 agente, 256K de contexto
#   agents     UD-Q4_K_XL, 3 agentes ao mesmo tempo, 256K de contexto somados (compartilhados)
#   uncensored   Q4_K_M sem censura (OpenUncensored), 1 agente. Padrão. Não testado.
#   -Images    liga a visão (precisa de ..\download-models.ps1 gguf-images)
# Variáveis: QWEN4_PORT (padrão 8000)
#   QWEN4_CPU_MOE  camadas com experts na RAM, não na GPU. Padrão para GPU de 16 GB: 18 (16K) a 28 (256K).
#                  GPU de 24 GB: use ~8. GPU de 12 GB: use ~32. Se faltar VRAM, aumente o valor.
param(
  [ValidateSet('fast', 'quality', 'agents', 'uncensored')][string]$Profile = 'uncensored',
  [ValidatePattern('^[0-9]+[kK]?$')][string]$Context = '262144',
  [switch]$Images,
  [string[]]$Extra = @()
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$server = Get-ChildItem -Path 'bin' -Recurse -Filter 'llama-server.exe' -ErrorAction SilentlyContinue |
  Sort-Object FullName | Select-Object -Last 1
if (-not $server) { throw 'Rode .\install.ps1 primeiro.' }
$quant = 'UD-Q4_K_XL'; $np = 1; $extraArgs = @(); $loadMode = 'none'; $modelFile = $null
$mtp = @('--spec-type', 'draft-mtp', '--spec-draft-n-max', '2')
switch ($Profile) {
  'quality' { $quant = 'UD-Q6_K_XL' }
  'agents'   { $np = 3; $loadMode = 'mmap'; $extraArgs += '--kv-unified' }
  'uncensored' {
    $quant = 'Q4_K_M-uncensored'; $modelFile = '..\models\Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf'
    # Este GGUF traz a cabeça MTP num arquivo separado. Sem o arquivo, o servidor liga sem previsão de tokens.
    if (Test-Path '..\models\mtp-Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf') { $mtp += @('-md', '..\models\mtp-Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf') }
    else { $mtp = @('--spec-type', 'none') }
  }  # mmap: com none, 3 slots estouram a VRAM
}
if ($Images) {
  if (-not (Test-Path '..\models\mmproj-F16.gguf')) { throw 'Rode ..\download-models.ps1 gguf-images' }
  $extraArgs += @('--mmproj', '..\models\mmproj-F16.gguf')
}
if (-not $modelFile) { $modelFile = "..\models\$quant\Qwen4-35B-A3B-$quant-00001-of-00002.gguf" }
if (-not (Test-Path $modelFile)) { throw "Modelo não encontrado. Rode ..\download-models.ps1 gguf-$($Profile -replace 'agents', 'fast')" }
if ($Context -match '^([0-9]+)[kK]$') { $ctx = [int]$Matches[1] * 1024 } else { $ctx = [int]$Context }
$port = 8000; if ($env:QWEN4_PORT) { $port = $env:QWEN4_PORT }
# Camadas com experts na RAM, medidas numa GPU de 16 GB: menos contexto deixa mais VRAM para os experts.
if ($ctx -le 16384) { $cpuMoe = 18 } elseif ($ctx -le 32768) { $cpuMoe = 20 } elseif ($ctx -le 65536) { $cpuMoe = 22 } elseif ($ctx -le 131072) { $cpuMoe = 24 } else { $cpuMoe = 28 }
if ($Profile -eq 'agents') { $cpuMoe = 28 }
if ($env:QWEN4_CPU_MOE) { $cpuMoe = $env:QWEN4_CPU_MOE }
Write-Host "Perfil $Profile ($quant), contexto $ctx, $cpuMoe camadas de experts na RAM. API: http://127.0.0.1:$port/v1  (modelo: qwen4)"
# -ncmoe: os experts das primeiras N camadas ficam na RAM, o resto na GPU.
# -ot per_layer_token_embd=CPU + --lazy-mode on: a tabela n-gram (engram) fica fora da GPU e é lida sob demanda.
$serverArgs = @(
  '-m', $modelFile, '-a', 'qwen4,qwen4-agentes', '--host', '127.0.0.1', '--port', $port,
  '-c', $ctx, '-np', $np, '-fa', 'on', '-ctk', 'q8_0', '-ctv', 'q8_0',
  '-ncmoe', $cpuMoe, '--load-mode', $loadMode, '--lazy-mode', 'on', '-ot', 'per_layer_token_embd=CPU',
  '--temp', '1.0', '--top-p', '0.95', '--top-k', '20', '--min-p', '0.0', '--jinja'
) + $mtp + $extraArgs + $Extra
& $server.FullName @args2
