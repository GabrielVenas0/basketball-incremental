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

local GamePasses: { [string]: GamePassDef } = {
  -- Valores e Ids provisórios: preencher com a lista de game passes
  ShootX2 = {
    Id = 0,
    DisplayName = "2x Shoot",
    Effects = { ShootMultiplier = 2 },
  },
  LuckX2 = {
    Id = 0,
    DisplayName = "2x Luck",
    Effects = { LuckMultiplier = 2 },
  },

  -- Compra única (o Roblox não deixa comprar o mesmo passe duas vezes) e o pacote é entregue uma só vez.
  -- Conteúdo provisório: ajustar na simulação de economia
  StarterPack = {
    Id = 0,
    DisplayName = "Starter Pack",
    Rewards = { Shoot = 5000, Rebirths = 3 },
  },
}

-- Compras repetíveis. Exemplo:
-- ShootPack1 = { Id = 123456, DisplayName = "Shoot Pack", Rewards = { Shoot = 10000 } },
local DevProducts: { [string]: DevProductDef } = {}

Public.GamePasses = GamePasses
Public.DevProducts = DevProducts

return Public
