--!strict
-- Catálogo de monetização. O servidor usa para vender e aplicar os efeitos; o cliente, para a UI.
-- Para vender algo novo: crie o item no Creator Hub e adicione uma entrada aqui.
-- Entradas com Id = 0 ainda não foram criadas no Creator Hub e são ignoradas pelo servidor.
-- O nome da entrada (a chave) é o identificador usado no código e na UI: não o troque depois de publicar.

-- Chaves aceitas: "Shoot" e "Rebirths"
export type Rewards = { [string]: number }

-- Chaves aceitas (o servidor aplica no arremesso):
--   ShootMultiplier: multiplica o Shoot de cada arremesso
--   BallAmountMultiplier: multiplica as bolas por arremesso (o Shoot do arremesso cresce junto)
--   LuckMultiplier: multiplica a chance das cestas raras. Conta como item aleatório pago:
--     não é oferecido onde o PolicyService restringe (ArePaidRandomItemsRestricted)
-- Vários passes se multiplicam (2x e 1,25x dão 2,5x)
export type Effects = { [string]: number }

export type GamePassDef = {
  Id: number,
  DisplayName: string,
  Disabled: boolean?, -- o servidor não abre a compra (ex.: efeito ainda não existe no jogo)
  Effects: Effects?, -- valem enquanto o jogador possuir o passe
  Rewards: Rewards?, -- entregues uma única vez, na primeira vez que o servidor vê o passe
}

export type DevProductDef = {
  Id: number,
  DisplayName: string,
  Disabled: boolean?, -- o servidor não abre a compra
  Rewards: Rewards, -- entregues a cada compra
}

local Public = {}

-- Preços em Robux ficam no Creator Hub; os do comentário são a proposta de 20/12/2026,
-- ajustada pela loja de referência (faixa de 19 a 349 R$, bundle de todos os passes a 1.249 R$).
-- Ids = 0: preencher depois de criar o item no Creator Hub.
-- Atenção: AutoShoot e RebirthX2 ainda não têm efeito no jogo (ver ROADMAP) e estão com
-- Disabled = true. Crie-os no Creator Hub com a venda desligada até a funcionalidade existir:
-- Disabled só impede a compra por dentro do jogo.
local GamePasses: { [string]: GamePassDef } = {
  -- 79 R$. Sem Effects: o sistema de Auto Shoot vai consultar Monetization.Owns(player, "AutoShoot")
  AutoShoot = {
    Id = 0,
    DisplayName = "Auto Shoot",
    Disabled = true,
  },
  -- 69 R$
  ShootX2 = {
    Id = 0,
    DisplayName = "2x Shoot",
    Effects = { ShootMultiplier = 2 },
  },
  -- 49 R$. Dobra as bolas por arremesso (como o "2x Bubble Amount" da referência); como o Shoot
  -- do arremesso é proporcional às bolas, equivale a 2x Shoot e se multiplica com o ShootX2
  BallsX2 = {
    Id = 0,
    DisplayName = "2x Shoot Amount",
    Effects = { BallAmountMultiplier = 2 },
  },
  -- 49 R$ (+22% no ganho médio, só). Item aleatório pago: o jogo mostra o painel de chances antes
  -- da compra; coloque as chances também na descrição do passe, que é vendido fora do jogo
  LuckyShots = {
    Id = 0,
    DisplayName = "Lucky Shots",
    Effects = { LuckMultiplier = 2 },
  },
  -- 99 R$. O servidor ainda não aplica RebirthMultiplier de passe (ver ROADMAP)
  RebirthX2 = {
    Id = 0,
    DisplayName = "2x Rebirth",
    Disabled = true,
    Effects = { RebirthMultiplier = 2 },
  },
  -- 99 R$ enquanto só dá +25% Shoot. Futuro: tag, aura, mais Diamonds (subir o efeito, não o preço)
  VIP = {
    Id = 0,
    DisplayName = "VIP",
    Effects = { ShootMultiplier = 1.25 },
  },
  -- 19 R$ (a referência vende o dela por 9 R$ como primeira compra). Compra única (o Roblox não deixa comprar o mesmo passe duas vezes) e o pacote é entregue uma só vez.
  -- Futuro: 3 Diamonds, poções e um acessório raro
  StarterPack = {
    Id = 0,
    DisplayName = "Starter Pack",
    Rewards = { Shoot = 25000 },
  },
}

-- Compras repetíveis. Quantidades provisórias: refazer com a simulação de economia.
-- Pacotes fixos de Shoot perdem valor conforme o jogador progride (ver ROADMAP)
local DevProducts: { [string]: DevProductDef } = {
  -- 25 R$
  ShootPack1 = { Id = 0, DisplayName = "5K Shoot", Rewards = { Shoot = 5000 } },
  -- 99 R$
  ShootPack2 = { Id = 0, DisplayName = "30K Shoot", Rewards = { Shoot = 30000 } },
  -- 299 R$
  ShootPack3 = { Id = 0, DisplayName = "200K Shoot", Rewards = { Shoot = 200000 } },
  -- 999 R$
  ShootPack4 = { Id = 0, DisplayName = "2M Shoot", Rewards = { Shoot = 2000000 } },

  -- 25 R$
  RebirthPack1 = { Id = 0, DisplayName = "5 Rebirths", Rewards = { Rebirths = 5 } },
  -- 99 R$
  RebirthPack2 = { Id = 0, DisplayName = "25 Rebirths", Rewards = { Rebirths = 25 } },
  -- 299 R$
  RebirthPack3 = { Id = 0, DisplayName = "150 Rebirths", Rewards = { Rebirths = 150 } },
  -- 999 R$
  RebirthPack4 = { Id = 0, DisplayName = "1K Rebirths", Rewards = { Rebirths = 1000 } },
}

Public.GamePasses = GamePasses
Public.DevProducts = DevProducts

return Public
