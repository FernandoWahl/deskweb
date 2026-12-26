# Plano de melhorias

> Ideias para o Mac e o Windows, levantadas em 26/12/2026, com o DeskWeb na 0.33.0. Os itens 1, 2, 3, 8 e 16 estão feitos e esperam a próxima versão. Os tamanhos são estimativas, e a ordem pode mudar.

Tudo aqui vale para os dois sistemas, menos o WinGet. O que já existe está no [README](../README.md), e as decisões do app do Windows em [MULTIPLATAFORMA.md](MULTIPLATAFORMA.md).

## Antes de começar

- [ ] Testar a 0.33.0 num PC real com Windows 11: dois monitores, suspender e voltar, bateria, tela bloqueada, uso de CPU e uma versão anterior à 24H2.

## Ordem sugerida

| Ordem | Item | Tamanho | Por quê |
|---|---|---|---|
| 1 | [Foto e vídeo como fundo](#1-foto-e-vídeo-como-fundo) | Médio | É o que se espera de um app de papel de parede |
| 2 | [Temas prontos](#2-temas-prontos) | Médio | A mesa fica pronta em um clique na primeira abertura |
| 3 | [Atualizar com um clique](#16-atualizar-com-um-clique) | Grande | Mantém as pessoas na versão nova |
| 4 | [Qualidade do ar, UV e chuva](#8-qualidade-do-ar-uv-e-chuva-na-próxima-hora) | Pequeno | Usa a Open-Meteo, que o app já consulta |

Os outros itens ainda não têm ordem.

## Para atrair mais gente

### 1. Foto e vídeo como fundo

Hoje, usar uma foto ou um vídeo pede montar um HTML.

- [x] Escolher ou arrastar um arquivo ou uma pasta de imagens e vídeos.
- [ ] Uma pasta diferente por monitor (hoje a lista é a mesma, com uma foto diferente em cada tela).
- [x] Trocar por tempo, em ordem ou sorteado.
- [x] Manter os widgets por cima.
- [x] Parar o vídeo nas mesmas pausas de Energia e trocar por um quadro parado com movimento reduzido.

**Decidido:** os arquivos ficam onde estão, sem cópia, e os vídeos nunca têm som.

### 2. Temas prontos

- [x] Um tema junta papel de parede, widgets, posições e opções.
- [x] Três temas iniciais: Dev, Minimalista e Foco.
- [x] Aplicar como perfil novo, sem apagar a mesa atual.
- [x] Oferecer os temas na apresentação da primeira abertura.

**Depende de:** nada. Pode usar o formato de perfis e de backup que já existe.

### 3. Compartilhar a mesa

- [x] Exportar o layout num arquivo e importar em outro computador.
- [x] Nunca levar contas, chaves, endereços `.ics`, URLs particulares nem o lugar da pessoa.
- [x] Mostrar o que vai no arquivo antes de salvar.
- [x] Ao importar, avisar que widgets de terceiros são código.

**Depende de:** o formato dos [temas](#2-temas-prontos), que deve ser o mesmo.

### 4. Vídeo curto da mesa

- [ ] Gravar 10 segundos pelo menu da mesa e salvar o arquivo.

**Ponto de partida:** o Lab já grava cenas (`web/src/lab/LabApp.vue`). Falta conferir como fazer o mesmo na janela do app em cada sistema.

## Papéis de parede

### 5. Espaço

- [ ] A Terra com dia e noite reais, nuvens opcionais e a posição da ISS.

**Ponto de partida:** a órbita da ISS já é calculada (`web/src/sky/iss.ts`).

### 6. Cidade brasileira ou litoral tropical

- [ ] Uma paisagem nova do Céu, com hora, tempo, estação e lua como as outras dez.

### 7. Abstrato calmo

- [ ] Gradientes que seguem a hora do dia, com consumo mais baixo que o do Céu. Medir antes e depois.

## Widgets

### 8. Qualidade do ar, UV e chuva na próxima hora

- [x] Um widget com índice de qualidade do ar, índice UV e chuva prevista.
- [x] Mostrar "sem dado" onde o serviço não cobre o lugar.

**Decidido:** o widget "Ar, UV e chuva" da Galeria consulta a Open-Meteo sozinho, sem mudança no app.

### 9. Notícias por RSS

- [ ] Um ou mais endereços RSS ou Atom, com título, fonte e hora. Um clique abre no navegador.
- [ ] Tratar o conteúdo do feed como texto, nunca como HTML.

### 10. Tarefas

- [ ] Começar por um arquivo Markdown local e depois avaliar Todoist e Microsoft To Do.

Cobre a falta do widget de lembretes no Windows. **A decidir:** só ler ou também marcar como feito.

### 11. Hábitos

- [ ] Marcação diária com sequência de dias, guardada no computador e incluída no backup.

### 12. Home Assistant

- [ ] Uma conta com endereço e token, e widgets de luz, temperatura e câmera.
- [ ] Começar só com leitura. Ligar e desligar vem depois, só no modo interação.

**Ponto de partida:** Ajustes › Contas, em que o app faz a chamada e o widget nunca vê a chave.

### 13. Gasto dos agentes de IA

- [ ] Tokens e custo por dia, ao lado dos cards atuais.

**A conferir:** quais agentes informam o uso. Onde não houver dado, mostrar só o que é medido, sem estimar custo.

## Uso no dia a dia

### 14. Perfis por monitor conectado e por app aberto

- [ ] Regra por monitor conectado (ex.: o do escritório ativa o Trabalho).
- [ ] Regra por app aberto.
- [ ] Definir qual regra vence. Hoje o Wi-Fi vale acima do horário.

### 15. Modo foco

- [ ] Um pomodoro que troca o perfil ou esconde widgets escolhidos e devolve tudo no fim, também se o app fechar no meio.

### 16. Atualizar com um clique

Até a 0.33.0, o app só avisava, e a pessoa baixava e instalava à mão.

- [x] Baixar, conferir a autenticidade do arquivo, instalar e reabrir.
- [x] No Homebrew, deixar a atualização com o `brew`.

**Decidido:** assinatura Ed25519 própria, com a chave no Keychain e fora do repositório. O certificado pago continua opcional: só reduziria os avisos do sistema na primeira instalação.

### 17. WinGet (só Windows)

- [ ] Publicar o instalador no repositório do WinGet e atualizar a cada release, como já é feito com o Homebrew.

**A conferir:** se o instalador sem assinatura passa na validação do WinGet.

## Pronto quando

Vale para cada item:

- funciona no Mac e no Windows, ou diz no manifesto e no README em qual funciona;
- tem teste para a regra nova;
- tem os textos em português, inglês e espanhol;
- respeita as pausas e o movimento reduzido de Ajustes › Energia;
- não manda dado da pessoa para fora sem ela ligar o recurso.
