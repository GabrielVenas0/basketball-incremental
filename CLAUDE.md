# Basketball Incremental

Jogo incremental de Roblox em Luau, sincronizado com Rojo. Estrutura de pastas e onde ajustar valores:
[README.md](README.md). Textos do jogo em inglês; comentários, avisos e docs em português.

## O que está no Git e o que não está

- **Git → Studio (Rojo):** tudo em `src/`, conforme `default.project.json`. Edite estes scripts só no
  disco, nunca pelo Studio ou MCP: a cópia de lá é sobrescrita pelo Rojo.
- **Só no place do Studio:** mapa, `MainHUD`, `SurfaceGuis` e scripts da UI como `FitModal` e
  `ModalController`. O Git não mostra essas mudanças: liste no handoff o caminho de cada instância alterada.
- O `rojo serve` sincroniza uma pasta só. Código em outro worktree não chega ao Studio.

## Arquitetura

- Um sistema por pasta em `src/Systems`: `Server.luau` vira `ServerScriptService.Services.<Nome>`,
  `Client.luau` vira `Controllers.<Nome>` e `Config.luau` vira `ReplicatedStorage.Configs.<Nome>Config`.
  Configs em `src/Shared` ficam direto em `ReplicatedStorage`.
- Sistema novo: copie `_Template` e adicione a entrada em `default.project.json`. Sem ela, não carrega.
- Os loaders chamam `Init` de todos os módulos, um por vez e **sem ordem garantida**, e depois `Start` em
  paralelo. `Init` liga eventos e não usa yield; esperas e loops ficam no `Start`.
- Módulos usam `--!strict`, tabelas `Local` (privado) e `Public` (retornado) e 2 espaços de indentação.
- `src/Shared/Packages` é código de terceiros: não edite.

## Autoridade servidor-cliente

- O servidor decide saldo, preço, chance, recompensa, tempo e posse. O cliente pede e desenha; checagem
  no cliente serve só para a UI, e o servidor sempre valida de novo.
- Todo argumento de `OnServerEvent` é `any`: valide tipo e conteúdo (existe na config, NaN, limites).
- Todo pedido tem cooldown por jogador; limpe as tabelas por jogador no `PlayerRemoving`.
- Mude saldo só pelo `Currency`. Não use yield entre checar o saldo e cobrar.
- Perfil só por `DataStoreManager.GetData`, que é `nil` enquanto carrega e depois da saída.
- Campo novo no perfil entra em `DEFAULT_PLAYER_DATA`; campo removido, em `REMOVED_FIELDS`. Callbacks de
  `OnLoaded` e `OnBeforeRelease` não usam yield.
- Item aleatório pago (inclui sorte e bolsas) respeita `Monetization.IsPaidRandomRestricted`.

## RemoteEvents, atributos e tags

- Declare o remote na lista de `RemoteManager.luau` e obtenha com `RemoteManager.GetEvent`. Não crie
  remotes em outro lugar.
- Sistema novo: um `<Sistema>Event`, com a ação no primeiro argumento (`"Sync"`, `"Equip"`…), e o servidor
  responde com o estado. Documente as duas direções em comentário acima do `GetEvent`, como em
  `Accessories/Server.luau`.
- O cliente envia `"Sync"` quando a UI está pronta; o servidor aguenta o pedido antes de o perfil carregar.
- Valores simples para várias UIs vão em atributos do `Player`, em PascalCase, **escritos só pelo servidor**
  (`Rebirths`, `Luck`, `DrinkRebirth`, `GearRebirth`). O cliente lê com padrão, pois podem ser `nil`.
- Tags em uso: `Upgrade_Button`, `Monetization_Button` (com o atributo `Item` no botão) e `Bag_Pedestal`
  (com o atributo `Bag` no Model).
- Não renomeie remote, atributo, tag ou instância sem buscar todos os usos em `src/` e no place.

## Papéis e lock do Studio

Quatro sessões, cada uma aberta com seu papel: `/orchestrator`, `/ui-papel`, `/map` e `/qa`. Todas usam **esta
mesma pasta e a mesma branch**, e dois papéis nunca editam o mesmo arquivo ao mesmo tempo. A passagem segue
[docs/HANDOFF_TEMPLATE.md](docs/HANDOFF_TEMPLATE.md).

**Só uma sessão por vez usa o MCP do Roblox Studio**, inclusive para ler ou dar Play: o Play de uma muda o
que a outra vê. O lock é o arquivo `.studio-lock` na raiz (fora do Git):

```bash
# Pegar: falha se já existir. Troque o papel e a feature
( set -C; echo "map | feature | $(date '+%F %T')" > .studio-lock ) || cat .studio-lock
# Soltar: só quem pegou
rm .studio-lock
```

- Se o lock for de outra sessão, não use o Studio e não apague o arquivo: avise o usuário e siga com o que
  dá para fazer no disco. Lock esquecido só é removido com o OK do usuário.
- Antes de soltar: pare o Play e escreva no handoff o que mudou no place e se foi salvo.
- Depois de pegar, escolha a instância com `list_roblox_studios`. Salvar o place, só se o usuário pedir;
  publicar é sempre com o usuário.

## Verificação

- `rojo build -o <arquivo temporário>.rbxl` confere só a estrutura do projeto, não erros de Luau.
- O teste de verdade é Play no Studio, com o lock e o Rojo conectado. No Studio, os perfis usam o
  DataStore `development`.
- Mudou preço, chance ou ganho: atualize as constantes de `tools/simulate_economy.py` e rode o simulador.
- Diga o que não foi testado.
