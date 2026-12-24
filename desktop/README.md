# DeskWeb para Windows

Prova de conceito da fase 1 do [plano](../docs/MULTIPLATAFORMA.md): um céu atrás dos ícones, com dados fixos
tirados do [contrato](../contract/README.md). Ainda não lê clima, sistema nem ajustes.

## Compilar

No Mac: `scripts/build-desktop.sh`. Sai em `build/windows/DeskWeb-windows.zip`, para x64 (o Windows 11 ARM também roda).

`cargo run` dentro de `desktop/` abre a página numa janela comum do Mac, para conferir sem o Windows.

## Testar no Windows 11

Extraia o `.zip` e abra `deskweb.exe`. O app fica na bandeja, perto do relógio: **Papel de parede**, **Clima ao vivo**, **Abrir a pasta
do registro** e **Sair**. Como não tem assinatura, o SmartScreen avisa: **Mais informações › Executar assim mesmo**.

| # | Teste | Esperado |
|---|---|---|
| 1 | Abrir o app | Céu atrás dos ícones, em toda a tela |
| 2 | Clicar, arrastar e abrir ícones; botão direito na área de trabalho | Tudo funciona como antes |
| 3 | Win+D duas vezes | O céu continua atrás dos ícones |
| 4 | Trocar o papel de parede do Windows | O céu continua ou volta em poucos segundos |
| 5 | Dois monitores com escalas diferentes | Cada um preenchido até a borda, texto nítido |
| 6 | Conectar e desconectar um monitor | As telas se ajustam em poucos segundos |
| 7 | Suspender e voltar | O céu continua, com a hora certa |
| 8 | Reiniciar o Explorer pelo Gerenciador de Tarefas | O céu volta em poucos segundos |
| 9 | Sair pela bandeja | O papel de parede do Windows reaparece |
| 10 | `medir-cpu.ps1` com tempo limpo e com chuva (`DESKWEB_TEMPO=65` antes de abrir, com Clima ao vivo ligado) | Anotar os números; em máquina virtual eles não servem de referência |

Se algo falhar, o arquivo `deskweb.log` da pasta do registro diz o que o app encontrou.
