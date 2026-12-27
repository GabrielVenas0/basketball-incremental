--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Services = ServerScriptService.Services
local Currency = require(Services.Currency)
local DataStoreManager = require(Services.DataStoreManager)
local Monetization = require(Services.Monetization)
local AccessoriesConfig = require(ReplicatedStorage:WaitForChild("AccessoriesConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Cliente -> servidor: ("Sync"), ("Open", bolsa) ou ("Equip", id).
-- Servidor -> cliente: (AccessoriesConfig.State, id sorteado?)
local AccessoriesEvent = RemoteManager.GetEvent("AccessoriesEvent")

local REQUEST_COOLDOWN = 0.15
local OPEN_COOLDOWN = 1 -- a animação de abertura no cliente dura mais que isso

local random = Random.new()
local nextRequestAt: { [Player]: number } = {}
local nextOpenAt: { [Player]: number } = {}
local multipliers: { [Player]: { [string]: number } } = {}
local changedCallbacks: { (Player) -> () } = {}

local Local = {}
local Public = {}

function Public.Init()
  AccessoriesEvent.OnServerEvent:Connect(Local.onRequest)
  DataStoreManager.OnLoaded(function(player)
    local data = DataStoreManager.GetData(player)
    if data then
      Local.refresh(player, data)
      Local.send(player, data)
    end
  end)
  Players.PlayerRemoving:Connect(function(player)
    nextRequestAt[player] = nil
    nextOpenAt[player] = nil
    multipliers[player] = nil
  end)
end

-- Multiplicador do acessório em uso (1 sem nenhum)
function Public.GetMultiplier(player: Player, stat: AccessoriesConfig.Stat): number
  local current = multipliers[player]
  return if current then current[stat] or 1 else 1
end

-- Chamado quando o jogador troca de acessório. Também ao carregar o perfil
function Public.OnChanged(callback: (Player) -> ())
  table.insert(changedCallbacks, callback)
end

function Local.onRequest(player: Player, action: any, argument: any)
  local now = os.clock()
  if now < (nextRequestAt[player] or 0) then return end
  nextRequestAt[player] = now + REQUEST_COOLDOWN

  -- Com o perfil ainda carregando, OnLoaded envia o estado
  local data = DataStoreManager.GetData(player)
  if not data then return end

  local result: string? = nil
  if action == "Open" then
    result = Local.open(player, data, argument)
  elseif action == "Equip" then
    Local.equip(player, data, argument)
  end
  Local.send(player, data, result)
end

-- As bolsas são item aleatório pago (Shoot e Rebirths podem vir de Robux): não abrem onde há restrição
function Local.open(player: Player, data: any, bagName: any): string?
  local bag = if type(bagName) == "string" then AccessoriesConfig.Bags[bagName] else nil
  if not bag or Monetization.IsPaidRandomRestricted(player) then return nil end

  local now = os.clock()
  if now < (nextOpenAt[player] or 0) then return nil end
  if Currency.Get(player, bag.Currency) < bag.Price then return nil end
  nextOpenAt[player] = now + OPEN_COOLDOWN

  Currency.Remove(player, bag.Currency, bag.Price)
  local slotName = AccessoriesConfig.SlotOrder[random:NextInteger(1, #AccessoriesConfig.SlotOrder)]
  local rarityIndex = Local.rollRarity(bag.Odds, random:NextNumber() * 100)
  local id = AccessoriesConfig.GetId(slotName, rarityIndex)

  local owned = data.Accessories.Owned
  owned[id] = (owned[id] or 0) + 1

  -- Um acessório melhor que o atual já entra em uso
  local _, equippedIndex = AccessoriesConfig.Parse(data.Accessories.Equipped[slotName])
  if rarityIndex > (equippedIndex or 0) then
    data.Accessories.Equipped[slotName] = id
    Local.refresh(player, data)
  end
  return id
end

-- `roll` vai de 0 a 100
function Local.rollRarity(odds: { number }, roll: number): number
  local last = 1
  for index, chance in odds do
    if chance > 0 then
      last = index
      if roll < chance then return index end
      roll -= chance
    end
  end
  return last -- só por arredondamento
end

-- Pedir o que já está em uso tira o acessório
function Local.equip(player: Player, data: any, id: any)
  local slotName = AccessoriesConfig.Parse(id)
  if not slotName or (data.Accessories.Owned[id] or 0) < 1 then return end

  local equipped = data.Accessories.Equipped
  equipped[slotName] = if equipped[slotName] == id then nil else id
  Local.refresh(player, data)
end

-- Recalcula os multiplicadores e publica como atributos (Gear<Stat>), lidos pelas UIs
function Local.refresh(player: Player, data: any)
  local current = {}
  for slotName, slot in AccessoriesConfig.Slots do
    local _, rarityIndex = AccessoriesConfig.Parse(data.Accessories.Equipped[slotName])
    local value = 1 + (if rarityIndex then slot.Bonuses[rarityIndex] else 0)
    current[slot.Stat] = value
    player:SetAttribute("Gear" .. slot.Stat, value)
  end
  multipliers[player] = current

  for _, callback in changedCallbacks do
    task.spawn(callback, player)
  end
end

function Local.send(player: Player, data: any, result: string?)
  AccessoriesEvent:FireClient(player, {
    Owned = data.Accessories.Owned,
    Equipped = data.Accessories.Equipped,
  }, result)
end

return Public
