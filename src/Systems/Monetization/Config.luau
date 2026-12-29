--!strict
-- Catálogo de monetização. O servidor usa para vender e aplicar os efeitos; o cliente, para a UI.
-- Para vender algo novo: crie o item no Creator Hub e adicione uma entrada aqui.
-- Entradas com Id = 0 ainda não foram criadas no Creator Hub e são ignoradas pelo servidor.
-- O nome da entrada (a chave) é o identificador usado no código e na UI: não o troque depois de publicar.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DrinksConfig = require(ReplicatedStorage:WaitForChild("DrinksConfig"))

-- Chaves aceitas: "Shoot", "Rebirths" e os nomes do DrinksConfig (ex.: ShootDrink1)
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
  Price: number, -- preço padrão em Robux, somado no Top Robux; mantenha igual ao do Creator Hub
  Disabled: boolean?, -- o servidor não abre a compra (ex.: efeito ainda não existe no jogo)
  Effects: Effects?, -- valem enquanto o jogador possuir o passe
  Rewards: Rewards?, -- entregues uma única vez, na primeira vez que o servidor vê o passe
  -- Pacotes avulsos que somam o mesmo conteúdo: a loja mostra esse total riscado ao lado do preço
  ValueOf: { [string]: number }?,
}

export type DevProductDef = {
  Id: number,
  DisplayName: string,
  Disabled: boolean?, -- o servidor não abre a compra
  Rewards: Rewards, -- entregues a cada compra
}

local Public = {}

-- Preços em Robux ficam no Creator Hub; os dos comentários são os de 25/12/2026, com Managed pricing
-- ligado (o preço que cada jogador vê pode ser menor). Uma UI de loja deve ler o preço do Roblox.
-- Id = 0: ainda não criado no Creator Hub.
-- Atenção: AutoShoot e RebirthX2 ainda não têm efeito no jogo (ver ROADMAP) e estão com
-- Disabled = true. A venda deles deve ficar desligada no Creator Hub até a funcionalidade existir:
-- Disabled só impede a compra por dentro do jogo.
local GamePasses: { [string]: GamePassDef } = {
  -- 79 R$. Sem Effects: o sistema de Auto Shoot vai consultar Monetization.Owns(player, "AutoShoot")
  AutoShoot = {
    Id = 2133658332,
    Price = 79,
    DisplayName = "Auto Shoot",
    Disabled = true,
  },
  -- 49 R$
  ShootX2 = {
    Id = 2130526477,
    Price = 49,
    DisplayName = "2x Shoot",
    Effects = { ShootMultiplier = 2 },
  },
  -- 69 R$. Dobra as bolas por arremesso (como o "2x Bubble Amount" da referência); como o Shoot
  -- do arremesso é proporcional às bolas, equivale a 2x Shoot e se multiplica com o ShootX2
  BallsX2 = {
    Id = 2132926182,
    Price = 69,
    DisplayName = "2x Shoot Amount",
    Effects = { BallAmountMultiplier = 2 },
  },
  -- 39 R$ (+22% no ganho médio, só). Item aleatório pago: o jogo mostra o painel de chances antes
  -- da compra; coloque as chances também na descrição do passe, que é vendido fora do jogo
  LuckyShots = {
    Id = 2132896128,
    Price = 39,
    DisplayName = "2x Luck",
    Effects = { LuckMultiplier = 2 },
  },
  -- 89 R$. O servidor ainda não aplica RebirthMultiplier de passe (ver ROADMAP)
  RebirthX2 = {
    Id = 2128808494,
    Price = 89,
    DisplayName = "2x Rebirth",
    Disabled = true,
    Effects = { RebirthMultiplier = 2 },
  },
  -- 79 R$, +25% Shoot. Futuro: tag, aura, mais Diamonds (subir o efeito, não o preço)
  VIP = {
    Id = 2133223965,
    Price = 79,
    DisplayName = "VIP",
    Effects = { ShootMultiplier = 1.25 },
  },
  -- 19 R$ (a referência vende o dela por 9 R$ como primeira compra). Compra única (o Roblox não deixa comprar o mesmo passe duas vezes) e o pacote é entregue uma só vez.
  -- Futuro: 3 Diamonds, poções e um acessório raro
  StarterPack = {
    Id = 2133004015,
    Price = 19,
    DisplayName = "Starter Pack",
    Rewards = { Shoot = 25000 },
  },
  -- Trilha premium do passe de batalha (ver BattlePassConfig). Sem Effects: o sistema BattlePass consulta
  -- Monetization.Owns. Preço provisório; falta criar no Creator Hub (ícone: assets/gamepasses/Battle Pass.png)
  BattlePass = {
    Id = 0,
    Price = 199,
    DisplayName = "Premium Battle Pass",
  },
  -- 1299 R$. Item aleatório pago, por causa do drink de sorte: coloque as chances na descrição
  DrinksBundle = {
    Id = 2133853132,
    Price = 1299,
    DisplayName = "Drinks Bundle",
    Rewards = { ShootDrink2 = 999, LuckDrink2 = 999, RebirthDrink2 = 999 },
    ValueOf = { ShootDrink2Pack = 333, LuckDrink2Pack = 333, RebirthDrink2Pack = 333 },
  },
}

-- Compras repetíveis. Quantidades provisórias: refazer com a simulação de economia.
-- Pacotes fixos de Shoot perdem valor conforme o jogador progride (ver ROADMAP)
local DevProducts: { [string]: DevProductDef } = {
  -- 29 R$
  ShootPack1 = { Id = 3752360016, DisplayName = "Starter Shoots", Rewards = { Shoot = 5000 } },
  -- 99 R$
  ShootPack2 = { Id = 3752359663, DisplayName = "Stack of Shoots", Rewards = { Shoot = 30000 } },
  -- 299 R$
  ShootPack3 = { Id = 3752360363, DisplayName = "Pile of Shoots", Rewards = { Shoot = 200000 } },
  -- 999 R$
  ShootPack4 = { Id = 3752360859, DisplayName = "Champion Bucket of Shoots", Rewards = { Shoot = 2000000 } },

  -- 25 R$
  RebirthPack1 = { Id = 0, DisplayName = "5 Rebirths", Rewards = { Rebirths = 5 } },
  -- 99 R$
  RebirthPack2 = { Id = 0, DisplayName = "25 Rebirths", Rewards = { Rebirths = 25 } },
  -- 299 R$
  RebirthPack3 = { Id = 0, DisplayName = "150 Rebirths", Rewards = { Rebirths = 150 } },
  -- 999 R$
  RebirthPack4 = { Id = 0, DisplayName = "1K Rebirths", Rewards = { Rebirths = 1000 } },

  -- Energy Drinks, 3 latas por compra. Preços: 29, 59, 39, 79, 59 e 139 R$.
  -- Os de sorte são item aleatório pago: o jogo mostra o painel de chances antes da compra
  ShootDrink1Pack = { Id = 3753295804, DisplayName = "3x Shoot Energy I", Rewards = { ShootDrink1 = 3 } },
  ShootDrink2Pack = { Id = 3753295917, DisplayName = "3x Shoot Energy II", Rewards = { ShootDrink2 = 3 } },
  LuckDrink1Pack = { Id = 3753296153, DisplayName = "3x Luck Energy I", Rewards = { LuckDrink1 = 3 } },
  LuckDrink2Pack = { Id = 3753296315, DisplayName = "3x Luck Energy II", Rewards = { LuckDrink2 = 3 } },
  RebirthDrink1Pack = { Id = 3753296547, DisplayName = "3x Rebirth Energy I", Rewards = { RebirthDrink1 = 3 } },
  RebirthDrink2Pack = { Id = 3753296722, DisplayName = "3x Rebirth Energy II", Rewards = { RebirthDrink2 = 3 } },
}

Public.GamePasses = GamePasses
Public.DevProducts = DevProducts

export type LuckBoost = { Name: string, Multiplier: number, IsDrink: boolean }

-- Aumento de sorte que o item dá, ou nil. Itens com sorte contam como item aleatório pago
function Public.GetLuckBoost(itemName: string): LuckBoost?
  local item: any = GamePasses[itemName] or DevProducts[itemName]
  if not item then return nil end
  if item.Effects and item.Effects.LuckMultiplier then
    return { Name = item.DisplayName, Multiplier = item.Effects.LuckMultiplier, IsDrink = false }
  end
  for reward in item.Rewards or {} do
    local drink = DrinksConfig.Drinks[reward]
    if drink and drink.Buff == "Luck" then
      return { Name = drink.DisplayName, Multiplier = drink.Multiplier, IsDrink = true }
    end
  end
  return nil
end

return Public
