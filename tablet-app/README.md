# App do tablet (PainelKiosk)

App Android mínimo (um `WebView` em tela cheia) que mostra o painel do PC no tablet HP (Android 4.2.2). Pacote
`com.brok.painelkiosk`, é o launcher (HOME) padrão do tablet e abre sozinho no boot.

## O que ele faz de diferente do app antigo (2026-12-14)

O app antigo abria o endereço do PC uma vez e, com o PC desligado, ficava na página de erro do WebView ("sem
conexão"). Este abre primeiro uma **página local dentro do APK** (`assets\inicio.html`):

1. começa preta; se o PC não responder em 3 s, mostra o **relógio** (mesmo visual do "modo relógio" do painel);
2. testa o PC a cada 4 s carregando `sonda.js` (arquivo de uma linha do `wwwroot` do painel) como `<script>`;
3. quando o PC responde, vai para o painel (`location.replace`). Depois disso quem cuida de uma queda do PC é o
   próprio painel (modo relógio da página, `src\PainelMonitor\wwwroot\app.js`);
4. se uma página do PC falhar ao carregar (`onReceivedError`), volta para a página local.

A hora do relógio é a do tablet em UTC-3 fixo (o tzdata do Android 4.2 ainda aplica horário de verão no Brasil).
Com o ano abaixo de 2026 (RTC no 1970 depois de o tablet ficar sem energia) mostra os segmentos apagados e
"aguardando a hora da internet", porque hora errada é pior que nenhuma. Para o tablet acertar a hora sozinho a
**data e hora automáticas** do Android têm de estar ligadas (`auto_time`, passo 3 da instalação).

O desenho do relógio existe em dois lugares (`assets\inicio.html` e o bloco "modo relógio" do `app.js`). Se mudar um,
mude o outro: os polígonos e as posições têm de continuar iguais.

## Estrutura

```
tablet-app\
├─ src\                        MainActivity.java e BootReceiver.java (pacote com.brok.painelkiosk)
├─ assets\inicio.html          página local (relógio + sonda do PC)
├─ base\                       AndroidManifest.xml, resources.arsc e layout do app antigo, sem mudar
├─ build.ps1                   compila, monta e assina o APK
└─ saida\                      PainelKiosk-novo.apk (gerado; não vai para o repositório)
```

Os ids do layout (`0x7f020000`) e do `WebView` (`0x7f040000`) estão fixos no `MainActivity.java` porque o manifest,
o layout e o `resources.arsc` vieram do app antigo sem mudar (o fonte antigo se perdeu).

## Compilar

Sem Gradle e sem o SDK completo. O `build.ps1` precisa de uma pasta de ferramentas **fora do projeto** (aponte em
`-Ferramentas` ou na variável de ambiente `PAINEL_ANDROID_BUILD`) com:

| Subpasta | Conteúdo |
|---|---|
| `jdk\jdk-17...\` | Microsoft OpenJDK 17 (zip, sem instalador) |
| `build-tools\android-14\` | Android build-tools 34 (`d8`, `zipalign`, `apksigner`) |
| `downloads\android-jar\android-4.1.1.4.jar` | classes do Android para compilar (Maven Central) |
| `chave\painelkiosk.jks` e `senha.txt` | chave de assinatura, criada na primeira execução |

Antes de compilar, ajuste a constante `PAINEL` em `assets\inicio.html` para o endereço do seu PC (no repositório
público ela vem como `<IP-DO-PC>`).

```powershell
$env:PAINEL_ANDROID_BUILD = '<pasta das ferramentas>'
.\build.ps1
```

Saída: `saida\PainelKiosk-novo.apk` (assinatura só v1, a única que o Android 4.2 entende; `minSdk` 17).

**Guarde uma cópia da pasta `chave\`** (fora do GitHub e do projeto). Sem a chave, a próxima versão também exigirá
desinstalar o app antes de instalar. Ela só vale para este app do tablet, mas não a publique.

## Instalar no tablet (cabo USB)

O app novo tem chave de assinatura diferente da do antigo, então o antigo precisa sair antes:

```powershell
adb uninstall com.brok.painelkiosk
adb install saida\PainelKiosk-novo.apk
adb shell settings put global auto_time 1
adb shell "input keyevent 3; sleep 1.5; input tap 684 270; sleep 1; input tap 370 395"
```

1. `uninstall` apaga também o launcher padrão salvo; o tablet fica no launcher de fábrica por uns segundos.
2. `install` roda o `dexopt` do Android: se disser `Success`, o dex é válido neste tablet.
3. `auto_time 1` liga a data/hora automática (estava em 0). Medido: de 1970 para a hora certa em ~2 s.
4. O último comando salva o "Painel BROK" como launcher padrão: HOME, toque no ícone "Painel BROK" (684, 270) e
   em "Sempre" (370, 395), coordenadas de 1024x600. O Vigia (o controlador do tablet, que roda no PC) derruba o seletor em até ~20 s, então
   a sequência tem de rodar inteira num comando. Confira em `adb shell dumpsys package`, seção "Preferred
   Activities": tem de existir `android.intent.action.MAIN` com `com.brok.painelkiosk/.MainActivity`.

**Atualizar depois** (mesma chave): `adb install -r saida\PainelKiosk-novo.apk` funciona sem desinstalar, mas **também
apaga o launcher padrão salvo** (medido em 2026-12-14). Repita o passo 4 e confira em "Preferred Activities". Se a
sequência de uma vez só não pegar (o seletor não apareceu), faça por partes: `input keyevent 3`, espere o seletor
"Complete a ação usando" aparecer (`dumpsys window windows`, `mCurrentFocus` = `ResolverActivity`) e só então toque
em "Painel BROK" e em "Sempre". Sem o launcher padrão salvo, o tablet que reinicia com o PC desligado fica no
seletor, não no relógio.

Para voltar ao app antigo: `adb uninstall com.brok.painelkiosk`, instalar o APK antigo (cópia guardada fora do
repositório, no backup feito antes da troca) e salvar o launcher padrão de novo.

O ADB por Wi-Fi do tablet se perde a cada reinício dele; volte a ligar pelo cabo e por `adb tcpip 5555`.

## Diagnóstico

```powershell
adb logcat -d -v time -s PainelKiosk:I
```

Linhas da página (`JS: inicio: ...`): `pagina local aberta`, `relogio na tela (PC nao respondeu)` e
`PC respondeu: abrindo o painel`. Erro de carregamento de página do PC: `erro <código> (<descrição>) em <url>`.

## Testado e não testado

- **Testado (2026-12-14):** compilação e assinatura (`apksigner verify`, `aapt dump badging`, `dexdump`);
  no navegador do PC, geometria do relógio idêntica à do modo relógio do painel, redirecionamento para o painel com
  o PC no ar e ramo de hora inválida; no tablet, instalação, hora automática, launcher padrão e reinício com o PC
  ligado (boot completo em 79 s; o app subiu como HOME sem seletor, mostrou o relógio por ~4 s enquanto o Wi-Fi
  subia e entrou no painel).
- **Não testado:** tablet reiniciando com o PC de fato desligado (ou bloqueado por firewall); tablet desligado de
  vez com perda do RTC; roteador sem internet.
