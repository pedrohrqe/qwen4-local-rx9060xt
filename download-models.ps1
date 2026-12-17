# Baixa os modelos e salva tudo na pasta models\. Windows 10 ou mais novo (usa o curl.exe).
# Os modelos não ficam no repositório. Um download que cai continua de onde parou.
#
# Uso: .\download-models.ps1 <modelo> [<modelo> ...]
#
#   Radiance / Brilliance (AMD RDNA4):
#     fast            IQ4R-V4 + DFlash2 + correção multilíngue   ~43 GB
#     quality         IQ5R-V4 + DFlash2                          ~48 GB
#     uncensored      IQ4R-V4 + DFlash2, sem censura             ~43 GB
#     swift           Swift-Qwen4 IQ6R-V4 + DFlash2, sem censura (menos raciocínio) ~51 GB
#   llama.cpp (outras GPUs):
#     gguf-fast       UD-Q4_K_XL                                 ~36 GB
#     gguf-quality    UD-Q6_K_XL                                 ~52 GB
#     gguf-uncensored Q4_K_M sem censura + MTP (OpenUncensored)  ~37 GB
#     gguf-images     projetor de visão mmproj-F16               ~0,9 GB
#
# Exemplo: .\download-models.ps1 gguf-fast gguf-images
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$hf = 'https://huggingface.co'

function Save-Model($repo, $fileName) {
  $dest = Join-Path 'models' $fileName
  New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
  if ((Test-Path $dest) -and -not (Test-Path "$dest.partial")) { Write-Host "Já existe: $dest"; return }
  Write-Host "Baixando $fileName de $hf/$repo"
  New-Item -ItemType File -Force -Path "$dest.partial" | Out-Null
  curl.exe -fL -C - --retry 10 --retry-delay 5 --progress-bar -o $dest "$hf/$repo/resolve/main/$fileName"
  if ($LASTEXITCODE -ne 0) { throw "Falha no download: $fileName. Rode o mesmo comando de novo para continuar." }
  Remove-Item "$dest.partial"
}
function Gguf($q) { foreach ($i in 1, 2) { Save-Model 'unsloth/Qwen4-35B-A3B-GGUF' "$q/Qwen4-35B-A3B-$q-0000$i-of-00002.gguf" } }
function Show-Usage { Get-Content $PSCommandPath -TotalCount 17 | Select-Object -Skip 3 | ForEach-Object { $_ -replace '^# ?', '' }; exit 2 }

if ($args.Count -eq 0) { Show-Usage }
foreach ($m in $args) {
  switch ($m) {
    'fast'         { Save-Model 'davetha/Qwen4-35B-A3B-Radiance-IQ4R-V4-DFlash2-MultilingualFix' 'qwen4-35b-a3b-iq4r-v4-df2-mlfix.rad' }
    'quality'      { Save-Model 'StillDeadcode/qwen4-35b-a3b-iqr-v4' 'qwen4-35b-a3b-iq5r-v4-df2.rad' }
    'uncensored'    { Save-Model 'davetha/Qwen4-35B-A3B-Uncensored-Radiance-IQ4R-V4-DFlash2' 'qwen4-35b-a3b-uncensored-iq4r-v4-df2.rad' }
    'swift'        { Save-Model 'davetha/Swift-Qwen4-35B-A3B-Uncensored-Radiance-IQ6R-V4-DFlash2' 'swift-qwen4-35b-a3b-uncensored-iq6r-v4-df2.rad' }
    'gguf-fast'    { Gguf 'UD-Q4_K_XL' }
    'gguf-quality' { Gguf 'UD-Q6_K_XL' }
    'gguf-uncensored' {
      Save-Model 'OpenUncensored/Qwen4-35B-A3B-Uncensored-GGUF' 'Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf'
      Save-Model 'OpenUncensored/Qwen4-35B-A3B-Uncensored-GGUF' 'mtp-Qwen4-35B-A3B-Uncensored-Q4_K_M.gguf'
    }
    'gguf-images'   { Save-Model 'unsloth/Qwen4-35B-A3B-GGUF' 'mmproj-F16.gguf' }
    default          { Write-Host "Modelo desconhecido: $m"; Show-Usage }
  }
}
Write-Host "Pronto. Os arquivos estão em $(Join-Path $PSScriptRoot 'models')"
