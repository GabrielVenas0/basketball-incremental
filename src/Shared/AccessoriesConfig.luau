--!strict
-- Acessórios: 4 tipos em 7 raridades, sorteados nas bolsas. Só um de cada tipo pode ser usado por vez.
-- O id salvo no perfil é "<Tipo>_<Raridade>" (ex.: Tape_Rare): não renomear

export type Stat = "Shoot" | "Rate" | "Luck" | "Rebirth"
export type Rarity = { Name: string, Color: Color3 }
export type Slot = {
  DisplayName: string,
  Stat: Stat,
  StatName: string,
  Bonuses: { number }, -- por raridade, na ordem de Rarities: 0.1 = +10%
  Icon: string, -- imagem branca, pintada com a cor da raridade
}
export type Bag = {
  DisplayName: string,
  Currency: "Shoot" | "Rebirths",
  Price: number,
  Odds: { number }, -- % por raridade, na ordem de Rarities; soma 100
  Icon: string,
}
export type State = {
  Owned: { [string]: number },
  Equipped: { [string]: string }, -- tipo -> id
}

local Public = {}

Public.Rarities = {
  { Name = "Common", Color = Color3.fromRGB(200, 206, 220) },
  { Name = "Uncommon", Color = Color3.fromRGB(90, 220, 120) },
  { Name = "Rare", Color = Color3.fromRGB(80, 165, 255) },
  { Name = "Epic", Color = Color3.fromRGB(190, 100, 255) },
  { Name = "Legendary", Color = Color3.fromRGB(255, 190, 50) },
  { Name = "Mythic", Color = Color3.fromRGB(255, 80, 95) },
  { Name = "Secret", Color = Color3.fromRGB(80, 255, 235) },
} :: { Rarity }

Public.SlotOrder = { "Tape", "Sleeve", "Mouthguard", "ShinGuard" }

Public.Slots = {
  Tape = {
    DisplayName = "Athletic Tape", Stat = "Shoot", StatName = "Shoot",
    Bonuses = { 0.1, 0.2, 0.35, 0.6, 1, 2, 4 }, Icon = "",
  },
  Sleeve = {
    DisplayName = "Arm Sleeve", Stat = "Rate", StatName = "Shoot Rate",
    Bonuses = { 0.05, 0.1, 0.15, 0.2, 0.3, 0.45, 0.6 }, Icon = "",
  },
  Mouthguard = {
    DisplayName = "Mouthguard", Stat = "Luck", StatName = "Luck",
    Bonuses = { 0.05, 0.1, 0.15, 0.25, 0.4, 0.6, 1 }, Icon = "",
  },
  ShinGuard = {
    DisplayName = "Shin Guard", Stat = "Rebirth", StatName = "Rebirths",
    Bonuses = { 0.1, 0.2, 0.35, 0.6, 1, 2, 4 }, Icon = "",
  },
} :: { [string]: Slot }

-- Dentro da raridade sorteada, os 4 tipos têm a mesma chance. A sorte do jogador não muda estas chances
Public.BagOrder = { "GymBag", "ProBag" }

Public.Bags = {
  GymBag = {
    DisplayName = "Gym Bag", Currency = "Shoot", Price = 100_000,
    Odds = { 55, 28, 12, 4, 0.9, 0.095, 0.005 }, Icon = "",
  },
  ProBag = {
    DisplayName = "Pro Bag", Currency = "Rebirths", Price = 25_000,
    Odds = { 0, 45, 33, 16, 5, 0.95, 0.05 }, Icon = "",
  },
} :: { [string]: Bag }

function Public.GetId(slotName: string, rarityIndex: number): string
  return slotName .. "_" .. Public.Rarities[rarityIndex].Name
end

-- Tipo e índice da raridade de um id, ou nil se não existir
function Public.Parse(id: any): (string?, number?)
  if type(id) ~= "string" then return nil, nil end
  local slotName, rarityName = string.match(id, "^(%a+)_(%a+)$")
  if not slotName or not Public.Slots[slotName] then return nil, nil end
  for index, rarity in Public.Rarities do
    if rarity.Name == rarityName then return slotName, index end
  end
  return nil, nil
end

return Public
