# Baixa o llama.cpp oficial (binário pronto) para a pasta bin\. Windows.
# Uso: .\instalar.ps1 [-Backend vulkan|cuda|rocm|cpu]
#   Sem -Backend: usa CUDA se houver nvidia-smi, senão Vulkan (AMD, Intel e NVIDIA).
param([ValidateSet('', 'vulkan', 'cuda', 'rocm', 'cpu')][string]$Backend = '')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$arch = 'x64'; if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { $arch = 'arm64' }
if (-not $Backend) {
  if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) { $Backend = 'cuda' } else { $Backend = 'vulkan' }
}
$cudart = $null
switch ($Backend) {
  'cuda'   { $pat = "bin-win-cuda-13.5-$arch.zip"; $cudart = "cudart-llama-bin-win-cuda-13.5-$arch.zip" }
  'rocm'   { $pat = 'bin-win-rocm-10.0-x64.zip' }
  'vulkan' { $pat = "bin-win-vulkan-$arch.zip" }
  'cpu'    { $pat = "bin-win-cpu-$arch.zip" }
}
$rels = Invoke-RestMethod 'https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=10' -Headers @{ 'User-Agent' = 'qwen4-local' }
$rel = $null; $asset = $null
foreach ($r in $rels) {
  $a = $r.assets | Where-Object { $_.name -like "llama-b*-$pat" } | Select-Object -First 1
  if ($a) { $rel = $r; $asset = $a; break }
}
if (-not $asset) { throw "Não achei o arquivo $pat nos releases do llama.cpp." }
$dest = Join-Path 'bin' ('llama-' + $rel.tag_name)
New-Item -ItemType Directory -Force -Path $dest | Out-Null
$zip = Join-Path 'bin' 'llama.zip'

function Baixar-Zip($url) {
  Write-Host "Baixando $url"
  curl.exe -fL --progress-bar -o $zip $url
  if ($LASTEXITCODE -ne 0) { throw "Falha no download: $url" }
  Expand-Archive -Force -Path $zip -DestinationPath $dest
  Remove-Item $zip
}

Baixar-Zip $asset.browser_download_url
if ($cudart) {
  $c = $rel.assets | Where-Object { $_.name -eq $cudart } | Select-Object -First 1
  if ($c) { Baixar-Zip $c.browser_download_url }
}
$server = Get-ChildItem -Path $dest -Recurse -Filter 'llama-server.exe' | Select-Object -First 1
& $server.FullName --list-devices
Write-Host "Pronto: $($server.FullName)"
