--!strict
-- Catálogo de monetização. O servidor usa para vender e aplicar os efeitos; o cliente, para a UI.
-- Para vender algo novo: crie o item no Creator Hub e adicione uma entrada aqui.
-- Entradas com Id = 0 ainda não foram criadas no Creator Hub e são ignoradas pelo servidor.
-- O nome da entrada (a chave) é o identificador usado no código e na UI: não o troque depois de publicar.

-- Chaves aceitas: "Shoot" e "Rebirths"
export type Rewards = { [string]: number }

-- Chaves aceitas (o servidor aplica no arremesso):
--   ShootMultiplier: multiplica o Shoot de cada arremesso
--   LuckMultiplier: multiplica a chance das cestas raras. Conta como item aleatório pago:
--     não é oferecido onde o PolicyService restringe (ArePaidRandomItemsRestricted)
-- Vários passes se multiplicam (2x e 1,25x dão 2,5x)
export type Effects = { [string]: number }

export type GamePassDef = {
  Id: number,
  DisplayName: string,
  Effects: Effects?, -- valem enquanto o jogador possuir o passe
  Rewards: Rewards?, -- entregues uma única vez, na primeira vez que o servidor vê o passe
}

export type DevProductDef = {
  Id: number,
  DisplayName: string,
  Rewards: Rewards, -- entregues a cada compra
}

local Public = {}

-- Preços em Robux ficam no Creator Hub; os do comentário são a proposta de 19/12/2026.
-- Ids = 0: preencher depois de criar o item no Creator Hub.
-- Atenção: AutoShoot, RebirthX2 e VIP ainda não têm efeito no jogo (ver ROADMAP). Crie os passes
-- no Creator Hub com a venda desligada até a funcionalidade existir.
local GamePasses: { [string]: GamePassDef } = {
  -- 39 R$. Sem Effects: o sistema de Auto Shoot vai consultar Monetization.Owns(player, "AutoShoot")
  AutoShoot = {
    Id = 0,
    DisplayName = "Auto Shoot",
  },
  -- 99 R$
  ShootX2 = {
    Id = 0,
    DisplayName = "2x Shoot",
    Effects = { ShootMultiplier = 2 },
  },
  -- 129 R$. Item aleatório pago: precisa do painel de chances (ver ROADMAP)
  LuckyShots = {
    Id = 0,
    DisplayName = "Lucky Shots",
    Effects = { LuckMultiplier = 2 },
  },
  -- 129 R$. O servidor ainda não aplica RebirthMultiplier de passe (ver ROADMAP)
  RebirthX2 = {
    Id = 0,
    DisplayName = "2x Rebirth",
    Effects = { RebirthMultiplier = 2 },
  },
  -- 189 R$. Futuro: tag, aura, mais Diamonds
  VIP = {
    Id = 0,
    DisplayName = "VIP",
    Effects = { ShootMultiplier = 1.25 },
  },
  -- 79 R$. Compra única (o Roblox não deixa comprar o mesmo passe duas vezes) e o pacote é entregue uma só vez.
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
  -- 4999 R$
  ShootPack5 = { Id = 0, DisplayName = "25M Shoot", Rewards = { Shoot = 25000000 } },

  -- 25 R$
  RebirthPack1 = { Id = 0, DisplayName = "5 Rebirths", Rewards = { Rebirths = 5 } },
  -- 99 R$
  RebirthPack2 = { Id = 0, DisplayName = "25 Rebirths", Rewards = { Rebirths = 25 } },
  -- 299 R$
  RebirthPack3 = { Id = 0, DisplayName = "150 Rebirths", Rewards = { Rebirths = 150 } },
  -- 999 R$
  RebirthPack4 = { Id = 0, DisplayName = "1K Rebirths", Rewards = { Rebirths = 1000 } },
  -- 4999 R$
  RebirthPack5 = { Id = 0, DisplayName = "10K Rebirths", Rewards = { Rebirths = 10000 } },
}

Public.GamePasses = GamePasses
Public.DevProducts = DevProducts

return Public
