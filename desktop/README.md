# DeskWeb para Windows

O app do Windows 11: a página atrás dos ícones, os Ajustes, os widgets, as galerias, os perfis e o resto do que existe no Mac.
Como instalar está no [README](../README.md#no-windows); decisões, situação e diferenças para o Mac, no
[plano](../docs/MULTIPLATAFORMA.md).

## Como é feito

| Caminho | Papel |
|---|---|
| `core/` | Regras e serviços em Rust, sem janela: ajustes, clima, métricas, perfis, agenda, galeria, API local e MCP |
| `desktop/src/` | O app em Tauri: janelas atrás dos ícones, bandeja, atalhos e integrações com o Windows |
| `web/src/settings/` | Janela de Ajustes, em Vue |
| `desktop/installer.nsi` | Instalador (NSIS), em português, inglês e espanhol |
| `contract/` | Casos e exemplos que os testes do Mac e do Windows compartilham ([contrato](../contract/README.md)) |

## Compilar

No Mac:

```zsh
brew install rustup mingw-w64 makensis && rustup target add x86_64-pc-windows-gnu
./scripts/build-desktop.sh
```

Saem em `build/windows/` o instalador (`DeskWeb-<versão>-setup.exe`) e o `DeskWeb-windows.zip`, para x64 (o Windows 11 ARM
também roda). `cargo test --workspace` roda os testes, também no Mac.

`cargo run` dentro de `desktop/` abre a página numa janela comum do Mac, para conferir sem o Windows.

## Onde ficam os arquivos

| O quê | Onde |
|---|---|
| Programa | `%LOCALAPPDATA%\Programs\DeskWeb` |
| Ajustes, widgets e papéis de parede | `%APPDATA%\app.deskweb.desktop` |
| Registro (`deskweb.log`) | `%LOCALAPPDATA%\app.deskweb.desktop\logs` |

## Testar no Windows 11

Abra o instalador. Como não tem assinatura, o SmartScreen avisa: **Mais informações › Executar assim mesmo**.

| # | Teste | Esperado | Situação |
|---|---|---|---|
| 1 | Abrir o app | Céu atrás dos ícones, em toda a tela | Passou |
| 2 | Selecionar e abrir ícones | Tudo funciona como antes | Passou |
| 3 | Arrastar ícones; botão direito na área de trabalho | Tudo funciona como antes | Falta |
| 4 | Win+D duas vezes | O céu continua atrás dos ícones | Passou |
| 5 | Trocar o papel de parede do Windows | O céu continua ou volta em poucos segundos | Passou |
| 6 | Reiniciar o Explorer pelo Gerenciador de Tarefas | O céu volta em poucos segundos | Passou |
| 7 | Sair pela bandeja | O papel de parede do Windows reaparece | Passou |
| 8 | Instalar, atualizar com o app aberto e desinstalar | Os ajustes ficam e o papel de parede do Windows volta | Passou |
| 9 | Dois monitores com escalas diferentes | Cada um preenchido até a borda, texto nítido | Falta |
| 10 | Conectar e desconectar um monitor | As telas se ajustam em poucos segundos | Falta |
| 11 | Suspender e voltar | O céu continua, com a hora certa | Falta |
| 12 | Bloquear a tela | A página pausa e volta ao desbloquear | Falta |
| 13 | Tirar o notebook da tomada | As pausas por bateria funcionam | Falta |
| 14 | Windows 11 anterior ao 24H2 | O mesmo do teste 1 | Falta |
| 15 | `medir-cpu.ps1` (vem no `.zip`) com tempo limpo e com chuva | Anotar os números; em máquina virtual eles não servem de referência | Falta num PC |

"Passou" quer dizer no Windows 11 24H2, em máquina virtual. Se algo falhar, o `deskweb.log` diz o que o app encontrou.

Variáveis de ambiente para testar, definidas antes de abrir o app:

| Variável | Efeito |
|---|---|
| `DESKWEB_TEMPO=65` | Troca a condição do tempo por um código WMO (65 = chuva forte); precisa do Clima ao vivo ligado |
| `DESKWEB_LOCAL=-8.05,-34.9` | Finge um lugar |
| `DESKWEB_VERSAO=0.32.2` | Finge outra versão, para ver o aviso de atualização |
