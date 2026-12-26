--!strict
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Currency = require(script.Parent.Currency)
local Monetization = require(script.Parent.Monetization)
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

local pendingSync: { [Player]: boolean } = {}

local Local = {}
local Public = {}

function Public.Init()
  UpgradeEvent.OnServerEvent:Connect(Public.BuyUpgrade)
  UpgradeSyncEvent.OnServerEvent:Connect(Local.sendSnapshot)
  -- Política e passes mudam o card de sorte e as chances mostradas
  Monetization.OnStateChanged(function(player)
    local data = DataStoreManager.GetData(player)
    if data then Public.SyncAll(player, data :: any) end
  end)
end

function Public.BuyUpgrade(player: Player, UpgradeName: string, isBuyMax: boolean)
  -- Os argumentos vêm do cliente: não confiar no tipo nem no conteúdo
  if type(UpgradeName) ~= "string" or not UpgradeConfig[UpgradeName] then return end

  local data = DataStoreManager.GetData(player)
  if not data then return end
  if Local.isBlocked(player, UpgradeName) then return end

  local currency = Local.getCurrency(UpgradeName)
  local Upgrade = Local.getState(data, UpgradeName)
  if Upgrade.Maxed then return end

  local upgradeCost = Local.getCost(data, UpgradeName, Upgrade.Level)
  if Currency.Get(player, currency) < upgradeCost then return end

  Currency.Remove(player, currency, upgradeCost)
  Upgrade.Level += 1
  if Upgrade.Level >= UpgradeConfig[UpgradeName].MaxLevel then
    Upgrade.Maxed = true
  end

  -- O desconto muda o preço dos upgrades de Shoot: reenvia todos os cards
  if UpgradeName == "ShootDiscount" then
    Public.SyncAll(player, data)
  else
    Local.sendUpgrade(player, data, UpgradeName)
  end

  -- Lê o saldo de novo: o de antes da compra já não vale
  local nextUpgradeCost = Local.getCost(data, UpgradeName, Upgrade.Level)
  if isBuyMax == true and not Upgrade.Maxed and nextUpgradeCost <= Currency.Get(player, currency) then
    Public.BuyUpgrade(player, UpgradeName, isBuyMax)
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
  player:SetAttribute("Luck", Monetization.GetLuck(player, Local.calculateBuff("ShootLuck", level)))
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

  -- Upgrades de Rebirth mostram "atual > próximo"
  local NextBuff = nil
  if currency == "Rebirths" then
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

  local data = DataStoreManager.GetData(player)
  while not data and player.Parent do
    task.wait(0.2)
    data = DataStoreManager.GetData(player)
  end

  if data then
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
  local cost = UpgradeConf.BaseCost * UpgradeConf.GrowthFactor ^ level

  -- O desconto de Rebirth vale só para os upgrades comprados com Shoot
  if Local.getCurrency(UpgradeName) == "Shoot" then
    cost *= 1 - Public.GetValue(data, "ShootDiscount")
  end

  -- A folga evita que o erro de ponto flutuante tire 1 de um preço exato
  return math.floor(cost + 1e-6)
end

return Public
