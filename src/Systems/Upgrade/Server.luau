--!strict
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Currency = require(script.Parent.Currency)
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
end

function Public.BuyUpgrade(player: Player, UpgradeName: string, isBuyMax: boolean)
  -- Os argumentos vêm do cliente: não confiar no tipo nem no conteúdo
  if type(UpgradeName) ~= "string" or not UpgradeConfig[UpgradeName] then return end

  local data = DataStoreManager.GetData(player)
  if not data then return end

  local currency = Local.getCurrency(UpgradeName)
  local Upgrade = Local.getState(data, UpgradeName)
  if Upgrade.Maxed then return end

  local upgradeCost = Local.getCost(UpgradeName, Upgrade.Level)
  if Currency.Get(player, currency) < upgradeCost then return end

  Currency.Remove(player, currency, upgradeCost)
  Upgrade.Level += 1
  if Upgrade.Level >= UpgradeConfig[UpgradeName].MaxLevel then
    Upgrade.Maxed = true
  end

  Local.sendUpgrade(player, UpgradeName, Upgrade)

  -- Lê o saldo de novo: o de antes da compra já não vale
  local nextUpgradeCost = Local.getCost(UpgradeName, Upgrade.Level)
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

-- Upgrades de Rebirth ficam em outra tabela do perfil, para o reset não apagá-los
function Local.getState(data: UpgradeData, UpgradeName: string): UpgradeState
  if Local.getCurrency(UpgradeName) == "Rebirths" then
    return data.RebirthUpgrades[UpgradeName]
  end
  return data.Upgrades[UpgradeName]
end

function Local.sendUpgrade(player: Player, UpgradeName: string, Upgrade: UpgradeState)
  local UpgradeBuff = Local.calculateBuff(UpgradeName, Upgrade.Level)
  local currency = Local.getCurrency(UpgradeName)

  -- Upgrades de Rebirth mostram "atual > próximo"; o multiplicador também vai por atributo
  local NextBuff = nil
  if currency == "Rebirths" then
    player:SetAttribute(UpgradeName, UpgradeBuff)
    if not Upgrade.Maxed then
      NextBuff = Local.calculateBuff(UpgradeName, Upgrade.Level + 1)
    end
  end

  UpgradeEvent:FireClient(player, {
    Name = UpgradeName,
    Level = Upgrade.Level,
    MaxLevel = UpgradeConfig[UpgradeName].MaxLevel,
    Buff = UpgradeBuff,
    NextBuff = NextBuff,
    Cost = Local.getCost(UpgradeName, Upgrade.Level),
    Currency = currency,
    Maxed = Upgrade.Maxed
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
    Local.sendUpgrade(player, UpgradeName, Local.getState(data, UpgradeName))
  end
end

function Local.calculateBuff(UpgradeName: string, UpgradeLevel: number): number
  local UpgradeConf = UpgradeConfig[UpgradeName]

  local buff = UpgradeConf.BaseValue + (UpgradeConf.Increment * UpgradeLevel)

  -- Evita exibir valores como 1.2000000000000002
  return math.round(buff * 100) / 100
end

-- Preço para comprar o próximo nível, partindo de `level`
function Local.getCost(UpgradeName: string, level: number): number
  local UpgradeConf = UpgradeConfig[UpgradeName]

  return math.floor(UpgradeConf.BaseCost * UpgradeConf.GrowthFactor ^ level)
end

return Public
