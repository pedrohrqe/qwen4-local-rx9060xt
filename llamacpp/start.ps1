# Liga o Qwen4 com o llama.cpp (Windows). Para com Ctrl+C.
# Uso: .\start.ps1 [rapido|qualidade|agentes] [-Imagens] [-Extra '-c','32768']
#   rapido     UD-Q4_K_XL, 1 agente, 256K de contexto
#   qualidade  UD-Q6_K_XL, 1 agente, 256K de contexto
#   agentes    UD-Q4_K_XL, 3 agentes ao mesmo tempo, 256K de contexto somados (compartilhados)
#   -Imagens   liga a visão (precisa de ..\download-models.ps1 gguf-imagens)
# Variáveis: QWEN4_CTX (contexto, padrão 262144), QWEN4_PORTA (padrão 8000)
#   QWEN4_CPU_MOE  camadas com experts na RAM, não na GPU (padrão 28, para GPU de 16 GB).
#                  GPU de 24 GB: use ~8. GPU de 12 GB: use ~32. Se faltar VRAM, aumente o valor.
param(
  [ValidateSet('rapido', 'qualidade', 'agentes')][string]$Perfil = 'rapido',
  [switch]$Imagens,
  [string[]]$Extra = @()
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$server = Get-ChildItem -Path 'bin' -Recurse -Filter 'llama-server.exe' -ErrorAction SilentlyContinue |
  Sort-Object FullName | Select-Object -Last 1
if (-not $server) { throw 'Rode .\install.ps1 primeiro.' }
$quant = 'UD-Q4_K_XL'; $np = 1; $mais = @(); $carga = 'none'
switch ($Perfil) {
  'qualidade' { $quant = 'UD-Q6_K_XL' }
  'agentes'   { $np = 3; $carga = 'mmap'; $mais += '--kv-unified' }  # mmap: com none, 3 slots estouram a VRAM
}
if ($Imagens) {
  if (-not (Test-Path '..\models\mmproj-F16.gguf')) { throw 'Rode ..\download-models.ps1 gguf-imagens' }
  $mais += @('--mmproj', '..\models\mmproj-F16.gguf')
}
$modelo = "..\models\$quant\Qwen4-35B-A3B-$quant-00001-of-00002.gguf"
if (-not (Test-Path $modelo)) { throw "Modelo não encontrado. Rode ..\download-models.ps1 gguf-$Perfil (o perfil agentes usa gguf-rapido)" }
$ctx = 262144; if ($env:QWEN4_CTX) { $ctx = $env:QWEN4_CTX }
$porta = 8000; if ($env:QWEN4_PORTA) { $porta = $env:QWEN4_PORTA }
$cpuMoe = 28; if ($env:QWEN4_CPU_MOE) { $cpuMoe = $env:QWEN4_CPU_MOE }
Write-Host "Perfil $Perfil ($quant). API: http://127.0.0.1:$porta/v1  (modelo: qwen4)"
# -ncmoe: os experts das primeiras N camadas ficam na RAM, o resto na GPU.
# -ot per_layer_token_embd=CPU + --lazy-mode on: a tabela n-gram (engram) fica fora da GPU e é lida sob demanda.
$args2 = @(
  '-m', $modelo, '-a', 'qwen4,qwen4-agentes', '--host', '127.0.0.1', '--port', $porta,
  '-c', $ctx, '-np', $np, '-fa', 'on', '-ctk', 'q8_0', '-ctv', 'q8_0',
  '-ncmoe', $cpuMoe, '--load-mode', $carga, '--lazy-mode', 'on', '-ot', 'per_layer_token_embd=CPU',
  '--spec-type', 'draft-mtp', '--spec-draft-n-max', '2',
  '--temp', '1.0', '--top-p', '0.95', '--top-k', '20', '--min-p', '0.0', '--jinja'
) + $mais + $Extra
& $server.FullName @args2
