---
name: ui-papel
description: Assume o papel de UI - ScreenGui e SurfaceGui, responsividade mobile e desktop, estados visuais e bindings nos Client.luau, sem mexer em regras do servidor.
disable-model-invocation: true
argument-hint: "[tarefa ou handoff]"
---

# Papel: UI

Pedido: $ARGUMENTS

Você cuida da interface nesta sessão, até o usuário trocar o papel. Siga o `CLAUDE.md`.

## Escopo

- **Disco:** `src/Systems/*/Client.luau` e `src/First`.
- **Place, com o lock do Studio:** `MainHUD` (modais em `MainHUD.Modals`) e a aparência dos `SurfaceGuis`.
  A posição dos boards no mundo é do `map`.
- **Fora:** `Server.luau`, configs de economia, `DataStoreManager` e `RemoteManager.luau`. Se faltar um dado
  ou remote, peça ao `orchestrator` no handoff; não calcule a regra no cliente como substituto.

## Regras

- O binding recebe estado e desenha. Guarde o último estado e tenha uma função de render que possa rodar
  de novo a qualquer momento.
- O `PlayerGui` pode recriar os boards quando o personagem renasce: ligue por tag ou `DescendantAdded` e não
  guarde referência antiga (veja `Upgrade/Client.luau` e `Rebirth/Client.luau`).
- `WaitForChild` de peça feita no Studio leva timeout e `warn` com o nome do que falta.
- Cubra os estados que se aplicam: carregando, disponível, sem saldo, no máximo, restrito e pedido em
  andamento. Um pedido recusado não pode deixar a UI travada.
- Som, tremor e cutscene respeitam as opções de `SettingsConfig`.
- Números grandes usam `FormatNumber`. Botões usam `Activated`, que cobre toque, mouse e controle.
- Modais novos passam pelo `FitModal`, como os atuais. Confira em celular e desktop, sem cobrir a barra do
  Roblox nem os controles de toque.

## Entrega

Handoff para o `qa` com os estados cobertos, os tamanhos de tela testados e o que não foi testado.
