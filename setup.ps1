# Assistente interativo: prepara e liga o Qwen4-35B-A3B neste computador. Windows.
# Uso: .\setup.ps1
# Se aparece um erro de "execution policy", rode antes: Set-ExecutionPolicy -Scope Process Bypass
# Ele confere a máquina, baixa o llama.cpp e o modelo, liga o servidor e abre a página no navegador.
# Com uma placa AMD RDNA4 (RX 9060, RX 9070, R9700), ele também oferece o Brilliance (porta do Radiance).
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

function Write-Title($text) { Write-Host ''; Write-Host $text -ForegroundColor Cyan }
function Write-Info($text) { Write-Host "  $text" }
# Pergunta de sim ou não: aceita S ou N (Enter = S).
function Confirm-Choice($text) {
  while ($true) {
    $r = Read-Host "$text (S/N) [S]"
    if (-not $r -or $r -match '^[sS]$') { return $true }
    if ($r -match '^[nN]$') { return $false }
    Write-Info 'Responda S ou N.'
  }
}
function Read-Menu($title, [string[]]$options) {
  Write-Title $title
  for ($i = 0; $i -lt $options.Count; $i++) { Write-Info "$($i + 1)) $($options[$i])" }
  while ($true) {
    $r = Read-Host '  Escolha [1]'; if (-not $r) { $r = '1' }
    if ($r -match '^[0-9]+$' -and [int]$r -ge 1 -and [int]$r -le $options.Count) { return [int]$r }
    Write-Info "Digite um número de 1 a $($options.Count)."
  }
}
function Read-Context($default) {
  Write-Title 'Contexto máximo (memória da conversa, em tokens)'
  Write-Info 'Menos contexto = mais velocidade e menos memória. Exemplos: 32k, 64k, 128k, 256k.'
  while ($true) {
    $r = Read-Host "  Contexto [$default]"; if (-not $r) { $r = $default }
    if ($r -match '^[0-9]+[kK]?$') { return $r }
    Write-Info 'Use um número inteiro, por exemplo 65536 ou 64k.'
  }
}

# 1. Máquina
Write-Title 'Qwen4-35B-A3B local: assistente de instalação'
$ram = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
$disk = [math]::Round((Get-PSDrive ($PSScriptRoot.Substring(0, 1))).Free / 1GB)
$gpus = (Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name }) -join '; '
Write-Info "RAM: $ram GB | Disco livre: $disk GB"
Write-Info "Placa de vídeo: $gpus"
if ($ram -lt 30) { Write-Info 'Aviso: o modelo pede 32 GB de RAM. Com menos, ele fica lento ou não liga.' }
if ($disk -lt 45) { Write-Info 'Aviso: o modelo ocupa de 36 a 48 GB. Libere espaço em disco antes de baixar.' }

# 2. Motor
$engine = 2
if ($gpus -match 'RX 90[67]0|R9700') {
  $engine = Read-Menu 'Escolha o motor' @(
    'Brilliance (porta do Radiance para Windows; mais rápido nesta placa; instalação manual)',
    'llama.cpp (instalação automática; funciona em qualquer placa)')
}

if ($engine -eq 1) {
  Write-Title 'Brilliance'
  Write-Info '1. A página de releases do Brilliance abre agora. Baixe o arquivo .zip do release mais novo.'
  Write-Info '2. Siga a seção "Installation" do README do Brilliance.'
  Write-Info '3. Use o perfil qwen4-35b-1card-16g se a placa tem 16 GB.'
  Write-Info '4. Baixe o modelo para a pasta models. Este assistente pode baixar agora.'
  Start-Process 'https://github.com/adamczhang/Brilliance/releases'
  $modelChoice = Read-Menu 'Qual modelo baixar para o Brilliance?' @(
    'Sem censura (padrão, 42,8 GB)', 'Normal, rápido (42,8 GB)', 'Normal, qualidade máxima (47,5 GB)', 'Nenhum agora')
  switch ($modelChoice) {
    1 { & .\download-models.ps1 uncensored }
    2 { & .\download-models.ps1 fast }
    3 { & .\download-models.ps1 quality }
  }
  Write-Title 'Pronto. O modelo fica na pasta models. Indique esse arquivo na configuração do Brilliance.'
  exit 0
}

# 3. llama.cpp
Write-Title 'llama.cpp'
if (Get-ChildItem -Path llamacpp\bin -Recurse -Filter llama-server.exe -ErrorAction SilentlyContinue) {
  Write-Info 'O llama.cpp já está instalado.'
} else {
  & .\llamacpp\install.ps1
}

$modelChoice = Read-Menu 'Escolha a versão do modelo' @(
  'Sem censura (padrão, Q4_K_M, 37 GB): remove as recusas do modelo',
  'Normal, rápida (UD-Q4_K_XL, 36 GB)',
  'Normal, qualidade (UD-Q6_K_XL, 52 GB, mais lenta)')
$modelArg = @('gguf-uncensored', 'gguf-fast', 'gguf-quality')[$modelChoice - 1]
$profileName = @('uncensored', 'fast', 'quality')[$modelChoice - 1]
$downloads = @($modelArg)
$images = $false
if (Confirm-Choice 'Quer enviar imagens para o modelo? (baixa mais 0,9 GB e usa mais memória)') { $images = $true; $downloads += 'gguf-images' }
$ctx = Read-Context '64k'

Write-Title 'Baixando o modelo (pode demorar; se parar, rode de novo e ele continua)'
& .\download-models.ps1 @downloads

$port = 8000; if ($env:QWEN4_PORT) { $port = $env:QWEN4_PORT }
Write-Title "Ligando o servidor. A página http://127.0.0.1:$port abre quando o modelo termina de carregar."
Write-Info 'O servidor fica nesta janela. Para desligar, aperte Ctrl+C.'
# Espera o servidor responder e abre o navegador, sem travar esta janela.
Start-Job -ArgumentList $port -ScriptBlock {
  param($p)
  for ($i = 0; $i -lt 300; $i++) {
    try { Invoke-WebRequest -UseBasicParsing -TimeoutSec 2 "http://127.0.0.1:$p/health" | Out-Null; Start-Process "http://127.0.0.1:$p"; return } catch { Start-Sleep 2 }
  }
} | Out-Null
if ($images) { & .\llamacpp\start.ps1 $profileName $ctx -Images } else { & .\llamacpp\start.ps1 $profileName $ctx }
