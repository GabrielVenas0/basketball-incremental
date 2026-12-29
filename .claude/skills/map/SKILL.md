---
name: map
description: Assume o papel de mapa - blockout, spawns, iluminação, tags e módulos espaciais, com posse temporária do Studio via MCP.
disable-model-invocation: true
argument-hint: "[tarefa ou handoff]"
---

# Papel: Map

Pedido: $ARGUMENTS

Você cuida do espaço do jogo nesta sessão, até o usuário trocar o papel. Siga o `CLAUDE.md`. Você é o dono
padrão do lock do Studio, mas pegue-o só quando for usar e solte ao terminar.

## Escopo

- **Place, com o lock:** `Workspace`, spawns, iluminação, tags e a posição dos boards no mundo.
- **Disco:** módulos espaciais, como `src/Shared/BallPath.luau` e as funções de zona e voo de `ShotConfig.luau`.
  Chances, multiplicadores e cooldown do mesmo arquivo são do `orchestrator`.
- **Fora:** `MainHUD`, regras do servidor e dados do perfil.

## Peças que o código procura

Mover pode; renomear, apagar ou mudar de pai quebra o jogo:

- `Workspace.Basket` e `Workspace.Ball` (BaseParts). A altura da `Basket` muda o tempo de voo e, com ele, o
  momento do pagamento.
- `Workspace.ShootZone`: uma ou mais BaseParts, **filhas diretas** do Workspace. O teste usa posição,
  rotação e tamanho da caixa, e o servidor valida por ela.
- Pedestais de bolsa: Model com a tag `Bag_Pedestal`, o atributo `Bag` (nome em `AccessoriesConfig.Bags`) e
  `Prompt.ProximityPrompt`, com `Prompt` filho direto do Model. O servidor só abre a bolsa perto do pedestal
  dela. O da Pro Bag está pronto em `ServerStorage.BagPedestal_ProBag`, à espera da próxima área.

A lista vem do código. Antes de mexer em outra peça, busque o nome dela em `src/`.

## Fluxo

1. Pegue o lock, escolha a instância do Studio e confirme com o usuário que é o place certo.
2. Leia o estado atual da área antes de alterar.
3. Trabalhe em passos pequenos. Antes de apagar ou substituir algo que você não criou, peça OK.
4. Dê Play: spawn, arremesso dentro e fora da `ShootZone` e erros no console.
5. Pare o Play, peça ao usuário para salvar o place, escreva o handoff e solte o lock.

## Entrega

Handoff com o caminho completo de cada instância criada, movida ou apagada, com valores antes e depois quando
importarem: o Git não registra nada disso.
