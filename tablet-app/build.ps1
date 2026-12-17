<#
.SYNOPSIS
  Compila e assina o app do tablet (PainelKiosk, com.brok.painelkiosk) sem Gradle nem SDK completo.

.DESCRIPTION
  Fonte do app que antes so' existia como APK (o fonte antigo se perdeu). Aqui:
    1. javac compila src\**\*.java contra o android.jar (Android 4.1.1.4, do Maven Central, so' com as classes do Android; o java.* vem do JDK, o codigo so' usa String/StringBuilder);
    2. d8 (build-tools) converte para classes.dex (min-api 17: o tablet e' Android 4.2.2);
    3. monta o APK com o manifest, o resources.arsc e o layout do app antigo (pasta base\, sem mudar)
       + classes.dex + assets\ (inicio.html, a pagina do relogio);
    4. zipalign + apksigner (so' assinatura v1, a unica que o Android 4.2 entende).

  Ferramentas (nao ficam no projeto): uma pasta com
    jdk\jdk-17...\                        Microsoft OpenJDK 17 (zip, sem instalador)
    build-tools\android-14\               Android build-tools 34 (d8, zipalign, apksigner)
    downloads\android-jar\android-4.1.1.4.jar
    chave\painelkiosk.jks + senha.txt     chave de assinatura (criada na 1a execucao; NAO vai para o GitHub)
  Passe a pasta em -Ferramentas ou na variavel de ambiente PAINEL_ANDROID_BUILD.

  Saida: saida\PainelKiosk-novo.apk
  Instalar no tablet: ver README.md desta pasta (a chave nova obriga a desinstalar o app antigo antes).
#>
param(
  [string]$Ferramentas = $env:PAINEL_ANDROID_BUILD,
  [string]$Saida = (Join-Path $PSScriptRoot 'saida')
)

$ErrorActionPreference = 'Stop'
# Roda um comando nativo: a saida (inclusive stderr, que o keytool/d8 usam para avisos) vai para a tela e so'
# o codigo de saida decide se falhou. No PS 5.1 com ErrorActionPreference=Stop o stderr viraria erro.
function Nativo([scriptblock]$cmd, [string]$erro) {
  $antes = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try { & $cmd 2>&1 | ForEach-Object { Write-Host "$_" } } finally { $ErrorActionPreference = $antes }
  if ($LASTEXITCODE -ne 0) { throw $erro }
}
if (-not $Ferramentas -or -not (Test-Path $Ferramentas)) {
  throw "Informe a pasta das ferramentas em -Ferramentas ou na variavel PAINEL_ANDROID_BUILD (veja o cabecalho deste script)."
}

function Primeiro($pasta, $filtro) {
  $r = Get-ChildItem $pasta -Directory -Filter $filtro -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 1
  if (-not $r) { throw "Nao achei '$filtro' em $pasta" }
  return $r.FullName
}

$jdk = Primeiro (Join-Path $Ferramentas 'jdk') 'jdk-*'
$bt = Primeiro (Join-Path $Ferramentas 'build-tools') 'android-*'
$androidJar = (Get-ChildItem (Join-Path $Ferramentas 'downloads\android-jar') -Filter 'android-*.jar' | Select-Object -First 1).FullName
$javac = Join-Path $jdk 'bin\javac.exe'
$keytool = Join-Path $jdk 'bin\keytool.exe'
foreach ($f in $javac, $keytool, (Join-Path $bt 'd8.bat'), (Join-Path $bt 'zipalign.exe'), (Join-Path $bt 'apksigner.bat'), $androidJar) {
  if (-not (Test-Path $f)) { throw "Faltando: $f" }
}
$env:JAVA_HOME = $jdk
$env:PATH = (Join-Path $jdk 'bin') + ';' + $env:PATH

# ---- chave de assinatura (so' na primeira vez) ----
$pastaChave = Join-Path $Ferramentas 'chave'
$ks = Join-Path $pastaChave 'painelkiosk.jks'
$senhaArq = Join-Path $pastaChave 'senha.txt'
if (-not (Test-Path $ks)) {
  New-Item -ItemType Directory -Force $pastaChave | Out-Null
  $rng = New-Object System.Security.Cryptography.RNGCryptoServiceProvider
  $b = New-Object byte[] 24
  $rng.GetBytes($b)
  $senha = ([BitConverter]::ToString($b) -replace '-', '').ToLower()
  [IO.File]::WriteAllText($senhaArq, $senha, [Text.Encoding]::ASCII)
  Nativo { & $keytool -genkeypair -keystore $ks -storetype PKCS12 -alias painelkiosk -keyalg RSA -keysize 2048 -validity 10950 -dname 'CN=PainelKiosk BROK' '-storepass:file' $senhaArq '-keypass:file' $senhaArq } 'keytool falhou'
  # so' o usuario atual le a pasta da chave
  Nativo { & icacls $pastaChave /inheritance:r /grant:r "$($env:USERNAME):(OI)(CI)F" } 'icacls falhou'
  Write-Host 'chave de assinatura criada (fica fora do projeto; faca copia dela, sem a chave o proximo update exige desinstalar de novo)'
}

# ---- limpa a saida ----
if (Test-Path $Saida) { Remove-Item $Saida -Recurse -Force }
$cls = Join-Path $Saida 'classes'
$dex = Join-Path $Saida 'dex'
New-Item -ItemType Directory -Force $cls, $dex | Out-Null

# ---- 1. javac ----
$fontes = Get-ChildItem (Join-Path $PSScriptRoot 'src') -Recurse -Filter *.java | ForEach-Object { $_.FullName }
Nativo { & $javac -encoding UTF-8 -source 8 -target 8 -Xlint:-options -classpath $androidJar -d $cls $fontes } 'javac falhou'

# ---- 2. d8 ----
$classes = Get-ChildItem $cls -Recurse -Filter *.class | ForEach-Object { $_.FullName }
Nativo { & (Join-Path $bt 'd8.bat') --release --min-api 17 --lib $androidJar --lib $jdk --output $dex $classes } 'd8 falhou'

# ---- 3. monta o APK (zip) ----
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$semAlinhar = Join-Path $Saida 'sem-alinhar.apk'
$zip = [IO.Compression.ZipFile]::Open($semAlinhar, 'Create')
function Entra($nome, $arquivo, $comprime) {
  $nivel = if ($comprime) { [IO.Compression.CompressionLevel]::Optimal } else { [IO.Compression.CompressionLevel]::NoCompression }
  [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $arquivo, $nome, $nivel)
}
$base = Join-Path $PSScriptRoot 'base'
Entra 'AndroidManifest.xml' (Join-Path $base 'AndroidManifest.xml') $true
Entra 'classes.dex' (Join-Path $dex 'classes.dex') $true
Entra 'resources.arsc' (Join-Path $base 'resources.arsc') $false
Entra 'res/layout/activity_main.xml' (Join-Path $base 'res\layout\activity_main.xml') $true
foreach ($a in Get-ChildItem (Join-Path $PSScriptRoot 'assets') -File) { Entra ('assets/' + $a.Name) $a.FullName $true }
$zip.Dispose()

# ---- 4. alinha e assina (v1) ----
$alinhado = Join-Path $Saida 'alinhado.apk'
Nativo { & (Join-Path $bt 'zipalign.exe') -f 4 $semAlinhar $alinhado } 'zipalign falhou'
$final = Join-Path $Saida 'PainelKiosk-novo.apk'
Nativo { & (Join-Path $bt 'apksigner.bat') sign --ks $ks --ks-key-alias painelkiosk '--ks-pass' "file:$senhaArq" --min-sdk-version 17 --v1-signing-enabled true --v2-signing-enabled false --v3-signing-enabled false --out $final $alinhado } 'apksigner falhou'
Nativo { & (Join-Path $bt 'apksigner.bat') verify --verbose --min-sdk-version 17 $final } 'apksigner verify falhou'

# limpa intermediarios
Remove-Item $semAlinhar, $alinhado -Force
Remove-Item (Join-Path $Saida 'sem-alinhar.apk.idsig'), (Join-Path $Saida 'PainelKiosk-novo.apk.idsig') -Force -ErrorAction SilentlyContinue

$h = (Get-FileHash $final -Algorithm SHA256).Hash
Write-Host ("OK: {0}  {1} bytes  SHA-256 {2}" -f $final, (Get-Item $final).Length, $h)
