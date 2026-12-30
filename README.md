# Basketball Incremental

Jogo incremental de basquete para Roblox: arremesse para ganhar **Shoot**, compre upgrades, faça
**Rebirth** e fique mais forte a cada rodada.

## O que está neste repositório

Só o código (Luau) e os ícones. O mapa e a interface ficam no place do Roblox Studio: um place gerado
do zero com `rojo build` não funciona sozinho, porque faltam peças como `Basket`, `Ball`, `ShootZone`,
`MainHUD` e `SurfaceGuis`.

| Pasta | Conteúdo |
|---|---|
| `src/First` | Tela de carregamento |
| `src/Shared` | Regras e configurações usadas pelo servidor e pelo cliente |
| `src/Systems` | Um sistema por pasta: `Server.luau`, `Client.luau` e `Config.luau` |
| `tools` | Simulador de economia |
| `assets/icons` | Ícones |

## Como desenvolver

1. Instale o [Aftman](https://github.com/LPGhatguy/aftman) e, na pasta do projeto, as ferramentas:

   ```bash
   aftman install
   ```

2. Abra o place do jogo no Roblox Studio, com o plugin do Rojo instalado.
3. Inicie o servidor e clique em **Connect** no plugin:

   ```bash
   rojo serve
   ```

Um sistema novo começa como cópia de `src/Systems/_Template` e precisa de uma entrada em
`default.project.json`.

## Onde ajustar

| O quê | Arquivo |
|---|---|
| Preços e níveis dos upgrades | `src/Systems/Upgrade/Config.luau` |
| Efeitos das bolas: chances e valores | `src/Shared/ShotConfig.luau` |
| Bolas: multiplicadores e ordem | `src/Shared/BallsConfig.luau` |
| Avisos no chat e cutscene | `src/Shared/AnnouncementsConfig.luau` |
| Passes e produtos | `src/Systems/Monetization/Config.luau` |
| Playtime e Daily Rewards | `src/Systems/Rewards/Config.luau` |
| Passe de batalha: níveis, recompensas e quests | `src/Systems/BattlePass/Config.luau` |
| Energy Drinks | `src/Shared/DrinksConfig.luau` |
| Placas da UpgradeTree | `src/Systems/UpgradeTree/Config.luau` |
| Camadas e máquinas de arremesso | `src/Systems/Layers/Config.luau` |
| Chefes | `src/Systems/Bosses/Config.luau` |

Comando para rodar o Simulador de economia: 

```bash
python3 tools/simulate_economy.py
```
