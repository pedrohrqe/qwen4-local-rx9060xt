# Baixa o Qwen4-35B-A3B em GGUF (Unsloth) para modelos\. Windows. Só precisa do curl.exe (Windows 10 ou mais novo).
# Uso: .\baixar-modelo.ps1 [rapido|qualidade|imagens]
#   rapido    UD-Q4_K_XL, ~36 GB (padrão)
#   qualidade UD-Q6_K_XL, ~52 GB
#   imagens   projetor de visão mmproj-F16, ~0,9 GB (use junto com um dos outros)
param([ValidateSet('rapido', 'qualidade', 'imagens')][string]$Perfil = 'rapido')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$repo = 'https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/resolve/main'

function Baixar($caminho) {
  $dest = Join-Path 'modelos' $caminho
  New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
  Write-Host "Baixando $caminho"
  curl.exe -fL -C - --retry 5 --progress-bar -o $dest "$repo/$caminho"
  if ($LASTEXITCODE -ne 0) { throw "Falha no download: $caminho" }
}
function Quant($q) { foreach ($i in 1, 2) { Baixar "$q/Qwen4-35B-A3B-$q-0000$i-of-00002.gguf" } }

switch ($Perfil) {
  'rapido'    { Quant 'UD-Q4_K_XL' }
  'qualidade' { Quant 'UD-Q6_K_XL' }
  'imagens'   { Baixar 'mmproj-F16.gguf' }
}
