--!strict
-- Energy Drinks: buffs temporários guardados no inventário do jogador.
-- Tomar outro do mesmo tipo soma o tempo. Com os dois tiers ativos, vale o maior, e o tempo do menor
-- fica parado até ele acabar. O tempo só corre com o jogador no servidor

export type Buff = "Shoot" | "Luck" | "Rebirth"
export type Drink = {
  Buff: Buff,
  Tier: number,
  Multiplier: number,
  DisplayName: string,
  Color: Color3,
  Icon: string, -- vazio enquanto a imagem não estiver no Roblox
}
export type State = {
  Owned: { [string]: number },
  Active: { [string]: number }, -- segundos restantes
}

local Public = {}

Public.DURATION = 600 -- segundos por lata

local ORANGE, GREEN, PURPLE = Color3.fromRGB(230, 120, 30), Color3.fromRGB(34, 150, 80), Color3.fromRGB(125, 65, 200)

Public.Drinks = {
  ShootDrink1 = { Buff = "Shoot", Tier = 1, Multiplier = 2, DisplayName = "Shoot Energy I", Color = ORANGE, Icon = "rbxassetid://133413741777953" },
  ShootDrink2 = { Buff = "Shoot", Tier = 2, Multiplier = 3, DisplayName = "Shoot Energy II", Color = ORANGE, Icon = "rbxassetid://102009368428873" },
  LuckDrink1 = { Buff = "Luck", Tier = 1, Multiplier = 2, DisplayName = "Luck Energy I", Color = GREEN, Icon = "rbxassetid://82484214294957" },
  LuckDrink2 = { Buff = "Luck", Tier = 2, Multiplier = 3, DisplayName = "Luck Energy II", Color = GREEN, Icon = "rbxassetid://74277986223055" },
  RebirthDrink1 = { Buff = "Rebirth", Tier = 1, Multiplier = 2, DisplayName = "Rebirth Energy I", Color = PURPLE, Icon = "rbxassetid://133401707551396" },
  RebirthDrink2 = { Buff = "Rebirth", Tier = 2, Multiplier = 3, DisplayName = "Rebirth Energy II", Color = PURPLE, Icon = "rbxassetid://74426594043936" },
} :: { [string]: Drink }

Public.Buffs = { "Shoot", "Luck", "Rebirth" } :: { Buff }

-- Drink que está valendo para o buff: o de maior tier com tempo restante
function Public.GetCurrent(active: { [string]: number }, buff: Buff): string?
  local current: string? = nil
  for name, seconds in active do
    local drink = Public.Drinks[name]
    if drink and drink.Buff == buff and seconds > 0
      and (not current or drink.Tier > Public.Drinks[current].Tier) then
      current = name
    end
  end
  return current
end

return Public
