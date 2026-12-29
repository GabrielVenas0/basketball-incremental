---
name: ui
description: Criar, ajustar ou revisar a interface (HUD, modais, boards, botões) do Basketball Incremental no Roblox Studio. Use também para análise completa de UI.
argument-hint: "[o que fazer, ex.: analisar o Shop no celular]"
---

# UI do Basketball Incremental

Pedido: $ARGUMENTS

Se o pedido estiver vazio, analise toda a interface e liste os erros, sem alterar nada.

Público americano, incluindo crianças. Textos do jogo em inglês. Celular primeiro.

## Antes de mexer
1. Leia o `README.md` e os `src/Systems/*/Client.luau` que usam a tela.
2. Pelo MCP do Roblox Studio, inspecione a UI e capture a tela. Copie cores, cantos, contornos e tamanhos do que já existe. Sem Studio conectado, diga que não viu a tela.
3. A UI fica no Studio, não no repositório. Não renomeie nem apague instâncias que o código procura pelo nome.
4. Compare os scripts do Studio com o repositório. Se divergirem, avise antes de qualquer mudança e não sobrescreva nenhum dos lados.
5. Mostre o que vai mudar e espere o OK antes de alterar o place. Peça para salvar uma cópia do place.

## Padrões
- Fonte FredokaOne.
- Boards: moldura colorida com dois pés e base, fundo azul-marinho, título em maiúsculas na cor do board e subtítulo. Molduras em `Workspace.Map.BoardFrames`.
- Modais: abrem e fecham por `MainHUD.ModalController` (incluir o novo na tabela `buttons`); `MainHUD.FitModal` impede que cubram os botões do Roblox.
- `MainHUD.ScreenInsets = DeviceSafeInsets`.
- `MenuButtons` à esquerda, `CurrenciesFrame` à direita.
- Ícones em `assets/icons`, 512x512. Hover pelo `MainHUD.IconHover`.
- Sem logos ou marcas reais.

## Como testar
- Playtest em 1920x1080 e iPhone 14 (`StudioDeviceSimulatorService`, pelo datamodel Client). Anote o aparelho simulado antes e restaure no fim.
- Abra cada modal pelo `MainHUD.OpenModal` e capture a tela. Veja também abas, rolagem, painel de chances, revelação de bolsa e duelo do chefe.
- Meça pelo tamanho na tela (`AbsoluteSize`, já com o `UIScale`), não pelo Offset.

## Métricas
| Critério | Passa quando |
|---|---|
| Área segura | nada cortado, sobreposto ou fora da tela |
| Toque | botões com cerca de 44 px ou mais no celular |
| Leitura | textos com cerca de 10 px ou mais no celular |
| Código | nomes usados pelos scripts intactos |
| Console | sem erros novos |

Classifique cada erro como Alta (impede ou atrapalha a ação), Média (dificulta) ou Baixa (acabamento).

## Ao entregar
Diga o que mudou, o que foi testado e o que não foi.
