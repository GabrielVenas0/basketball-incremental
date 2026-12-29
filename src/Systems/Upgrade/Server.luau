--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Currency = require(script.Parent.Currency)
local Monetization = require(script.Parent.Monetization)
local Drinks = require(script.Parent.Drinks)
local Accessories = require(script.Parent.Accessories)
local DataStoreManager = require(ServerScriptService.Services.DataStoreManager)
local UpgradeConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("UpgradeConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local UpgradeEvent = RemoteManager.GetEvent("UpgradeEvent")
local UpgradeSyncEvent = RemoteManager.GetEvent("UpgradeSyncEvent")

type UpgradeState = { Level: number, Maxed: boolean }
type UpgradeData = {
  Upgrades: { [string]: UpgradeState },
  RebirthUpgrades: { [string]: UpgradeState },
}

-- Corta spam do remote; é mais curto que o intervalo entre cliques reais
local BUY_COOLDOWN = 0.05
local SYNC_COOLDOWN = 1

local nextBuyAt: { [Player]: number } = {}
local nextSyncAt: { [Player]: number } = {}
local pendingSync: { [Player]: boolean } = {}

local Local = {}
local Public = {}

function Public.Init()
  UpgradeEvent.OnServerEvent:Connect(Local.onBuyRequest)
  UpgradeSyncEvent.OnServerEvent:Connect(Local.sendSnapshot)
  Players.PlayerRemoving:Connect(function(player)
    nextBuyAt[player] = nil
    nextSyncAt[player] = nil
  end)
  -- Política e passes mudam o card de sorte e as chances mostradas
  Monetization.OnStateChanged(function(player)
    local data = DataStoreManager.GetData(player)
    if data then Public.SyncAll(player, data :: any) end
  end)
  Drinks.OnChanged(Local.onBuffsChanged)
  Accessories.OnChanged(Local.onBuffsChanged)
end

-- Drinks e acessórios de sorte mudam as chances mostradas no Profile
function Local.onBuffsChanged(player: Player)
  local data = DataStoreManager.GetData(player)
  if data then Local.publishLuck(player, Local.getState(data :: any, "ShootLuck").Level) end
end

function Local.onBuyRequest(player: Player, UpgradeName: any, isBuyMax: any)
  local now = os.clock()
  if now < (nextBuyAt[player] or 0) then return end
  nextBuyAt[player] = now + BUY_COOLDOWN

  Public.BuyUpgrade(player, UpgradeName, isBuyMax)
end

-- Compra um nível, ou todos os que o saldo permitir com `isBuyMax`
function Public.BuyUpgrade(player: Player, UpgradeName: any, isBuyMax: any)
  -- Os argumentos vêm do cliente: não confiar no tipo nem no conteúdo
  if type(UpgradeName) ~= "string" or not UpgradeConfig[UpgradeName] then return end

  local data = DataStoreManager.GetData(player)
  if not data then return end
  if Local.isBlocked(player, UpgradeName) then return end

  local currency = Local.getCurrency(UpgradeName)
  local Upgrade = Local.getState(data, UpgradeName)
  local maxLevel = UpgradeConfig[UpgradeName].MaxLevel
  local balance = Currency.Get(player, currency)
  local spent = 0
  local level = Upgrade.Level

  while level < maxLevel do
    local cost = Local.getCost(data, UpgradeName, level)
    if balance - spent < cost then break end
    spent += cost
    level += 1
    if isBuyMax ~= true then break end
  end
  if level == Upgrade.Level then return end

  Currency.Remove(player, currency, spent)
  DataStoreManager.AddLifetime(player, "UpgradeLevels", level - Upgrade.Level)
  Upgrade.Level = level
  Upgrade.Maxed = level >= maxLevel

  -- O desconto muda o preço dos upgrades de Shoot: reenvia todos os cards
  if UpgradeName == "ShootDiscount" then
    Public.SyncAll(player, data)
  else
    Local.sendUpgrade(player, data, UpgradeName)
  end
end

-- Valor atual do upgrade (o buff aplicado); usado por quem precisa do multiplicador
function Public.GetValue(data: UpgradeData, UpgradeName: string): number
  return Local.calculateBuff(UpgradeName, Local.getState(data, UpgradeName).Level)
end

function Local.getCurrency(UpgradeName: string): string
  return UpgradeConfig[UpgradeName].Currency or "Shoot"
end

-- ShootLuck muda as chances de um sorteio e pode ser comprado com Shoot vindo de Robux:
-- é item aleatório pago, bloqueado onde o PolicyService restringe
function Local.isBlocked(player: Player, UpgradeName: string): boolean
  return UpgradeName == "ShootLuck" and Monetization.IsPaidRandomRestricted(player)
end

-- Atributos lidos pelo painel de chances do cliente
function Local.publishLuck(player: Player, level: number)
  player:SetAttribute("PaidRandomRestricted", Monetization.IsPaidRandomRestricted(player))
  player:SetAttribute("LuckLevel", level)
  player:SetAttribute("LuckPassMultiplier", Monetization.GetMultiplier(player, "LuckMultiplier"))
  player:SetAttribute("Luck", Monetization.GetLuck(player, Local.calculateBuff("ShootLuck", level)
    * Accessories.GetMultiplier(player, "Luck")))
  -- Efeitos dos passes, mostrados no Profile
  player:SetAttribute("PassShootMultiplier", Monetization.GetMultiplier(player, "ShootMultiplier"))
  player:SetAttribute("PassBallMultiplier", Monetization.GetMultiplier(player, "BallAmountMultiplier"))
end

-- Upgrades de Rebirth ficam em outra tabela do perfil, para o reset não apagá-los
function Local.getState(data: UpgradeData, UpgradeName: string): UpgradeState
  if Local.getCurrency(UpgradeName) == "Rebirths" then
    return data.RebirthUpgrades[UpgradeName]
  end
  return data.Upgrades[UpgradeName]
end

function Local.sendUpgrade(player: Player, data: UpgradeData, UpgradeName: string)
  local Upgrade = Local.getState(data, UpgradeName)
  local UpgradeBuff = Local.calculateBuff(UpgradeName, Upgrade.Level)
  local currency = Local.getCurrency(UpgradeName)

  -- O valor atual vai por atributo (Profile e outros painéis do cliente)
  player:SetAttribute(UpgradeName, UpgradeBuff)

  -- Upgrades de Rebirth mostram "atual > próximo". A sorte também: por ser item aleatório pago, o
  -- efeito precisa aparecer em números antes da compra (as chances ficam no menu Profile)
  local NextBuff = nil
  if currency == "Rebirths" or UpgradeName == "ShootLuck" then
    if not Upgrade.Maxed then
      NextBuff = Local.calculateBuff(UpgradeName, Upgrade.Level + 1)
    end
  end

  if UpgradeName == "ShootLuck" then
    Local.publishLuck(player, Upgrade.Level)
  end

  UpgradeEvent:FireClient(player, {
    Name = UpgradeName,
    Level = Upgrade.Level,
    MaxLevel = UpgradeConfig[UpgradeName].MaxLevel,
    Buff = UpgradeBuff,
    NextBuff = NextBuff,
    Cost = Local.getCost(data, UpgradeName, Upgrade.Level),
    IsPercent = UpgradeConfig[UpgradeName].IsPercent,
    Currency = currency,
    Maxed = Upgrade.Maxed,
    Restricted = Local.isBlocked(player, UpgradeName)
  })
end

-- O cliente pede o estado quando a UI está pronta; o perfil pode ainda estar carregando
function Local.sendSnapshot(player: Player)
  if pendingSync[player] then return end
  pendingSync[player] = true

  -- Pedidos seguidos viram uma resposta só, atrasada, em vez de se perderem
  local wait = (nextSyncAt[player] or 0) - os.clock()
  if wait > 0 then task.wait(wait) end

  local data = DataStoreManager.GetData(player)
  while not data and player.Parent do
    task.wait(0.2)
    data = DataStoreManager.GetData(player)
  end

  if data and player.Parent then
    nextSyncAt[player] = os.clock() + SYNC_COOLDOWN
    Public.SyncAll(player, data)
  end

  pendingSync[player] = nil
end

-- Envia o estado de todos os upgrades; usado ao entrar e depois de um Rebirth
function Public.SyncAll(player: Player, data: UpgradeData)
  for UpgradeName in pairs(UpgradeConfig) do
    Local.sendUpgrade(player, data, UpgradeName)
  end
end

function Local.calculateBuff(UpgradeName: string, UpgradeLevel: number): number
  local UpgradeConf = UpgradeConfig[UpgradeName]

  local buff = UpgradeConf.BaseValue + (UpgradeConf.Increment * UpgradeLevel)

  -- Evita exibir valores como 1.2000000000000002
  return math.round(buff * 100) / 100
end

-- Preço para comprar o próximo nível, partindo de `level`
function Local.getCost(data: UpgradeData, UpgradeName: string, level: number): number
  local UpgradeConf = UpgradeConfig[UpgradeName]
  if level >= UpgradeConf.MaxLevel then return 0 end -- no máximo: não há o que comprar

  local cost: number
  if UpgradeConf.Costs then
    cost = UpgradeConf.Costs[level + 1]
  else
    cost = assert(UpgradeConf.BaseCost) * assert(UpgradeConf.GrowthFactor) ^ level
  end

  -- O desconto de Rebirth vale só para os upgrades comprados com Shoot
  if Local.getCurrency(UpgradeName) == "Shoot" then
    cost *= 1 - Public.GetValue(data, "ShootDiscount")
  end

  -- A folga evita que o erro de ponto flutuante tire 1 de um preço exato
  return math.floor(cost + 1e-6)
end

return Public
