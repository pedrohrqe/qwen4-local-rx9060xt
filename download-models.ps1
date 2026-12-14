# Baixa os modelos e salva tudo na pasta models\. Windows 10 ou mais novo (usa o curl.exe).
# Os modelos não ficam no repositório. Um download que cai continua de onde parou.
#
# Uso: .\download-models.ps1 <modelo> [<modelo> ...]
#
#   Radiance / Brilliance (AMD RDNA4):
#     rapido          IQ4R-V4 + DFlash2 + correção multilíngue   ~43 GB
#     qualidade       IQ5R-V4 + DFlash2                          ~48 GB
#     sem-censura     IQ4R-V4 + DFlash2, sem censura             ~43 GB
#   llama.cpp (outras GPUs):
#     gguf-rapido     UD-Q4_K_XL                                 ~36 GB
#     gguf-qualidade  UD-Q6_K_XL                                 ~52 GB
#     gguf-imagens    projetor de visão mmproj-F16               ~0,9 GB
#
# Exemplo: .\download-models.ps1 gguf-rapido gguf-imagens
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$hf = 'https://huggingface.co'

function Baixar($repo, $arquivo) {
  $dest = Join-Path 'models' $arquivo
  New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
  if ((Test-Path $dest) -and -not (Test-Path "$dest.parcial")) { Write-Host "Já existe: $dest"; return }
  Write-Host "Baixando $arquivo de $hf/$repo"
  New-Item -ItemType File -Force -Path "$dest.parcial" | Out-Null
  curl.exe -fL -C - --retry 10 --retry-delay 5 --progress-bar -o $dest "$hf/$repo/resolve/main/$arquivo"
  if ($LASTEXITCODE -ne 0) { throw "Falha no download: $arquivo. Rode o mesmo comando de novo para continuar." }
  Remove-Item "$dest.parcial"
}
function Gguf($q) { foreach ($i in 1, 2) { Baixar 'unsloth/Qwen4-35B-A3B-GGUF' "$q/Qwen4-35B-A3B-$q-0000$i-of-00002.gguf" } }
function Uso { Get-Content $PSCommandPath -TotalCount 15 | Select-Object -Skip 3 | ForEach-Object { $_ -replace '^# ?', '' }; exit 2 }

if ($args.Count -eq 0) { Uso }
foreach ($m in $args) {
  switch ($m) {
    'rapido'         { Baixar 'davetha/Qwen4-35B-A3B-Radiance-IQ4R-V4-DFlash2-MultilingualFix' 'qwen4-35b-a3b-iq4r-v4-df2-mlfix.rad' }
    'qualidade'      { Baixar 'StillDeadcode/qwen4-35b-a3b-iqr-v4' 'qwen4-35b-a3b-iq5r-v4-df2.rad' }
    'sem-censura'    { Baixar 'davetha/Qwen4-35B-A3B-Uncensored-Radiance-IQ4R-V4-DFlash2' 'qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad' }
    'gguf-rapido'    { Gguf 'UD-Q4_K_XL' }
    'gguf-qualidade' { Gguf 'UD-Q6_K_XL' }
    'gguf-imagens'   { Baixar 'unsloth/Qwen4-35B-A3B-GGUF' 'mmproj-F16.gguf' }
    default          { Write-Host "Modelo desconhecido: $m"; Uso }
  }
}
Write-Host "Pronto. Os arquivos estão em $(Join-Path $PSScriptRoot 'models')"
