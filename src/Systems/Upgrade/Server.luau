--!strict
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Currency = require(script.Parent.Currency)
local DataStoreManager = require(ServerScriptService.Services.DataStoreManager) 
local UpgradeConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("UpgradeConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local UpgradeEvent = RemoteManager.GetEvent("UpgradeEvent")
local UpgradeSyncEvent = RemoteManager.GetEvent("UpgradeSyncEvent")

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

  local PlayerShoot = data.leaderstats.Shoot
  local Upgrade = data.Upgrades[UpgradeName] :: {Level: number, Maxed: boolean}
  local UpgradeMaxed = Upgrade.Maxed
  if UpgradeMaxed then return end

  local upgradeCost = Local.getCost(UpgradeName, Upgrade.Level)

  if PlayerShoot < upgradeCost then return end

  Currency.Remove(player, "Shoot",upgradeCost)
  data.Upgrades[UpgradeName].Level += 1
  if data.Upgrades[UpgradeName].Level >= UpgradeConfig[UpgradeName].MaxLevel then
    data.Upgrades[UpgradeName].Maxed = true 
  end

  local nextUpgradeCost = Local.getCost(UpgradeName, Upgrade.Level)

  Local.sendUpgrade(player, UpgradeName, Upgrade)

  if isBuyMax == true and nextUpgradeCost <= PlayerShoot then
    Public.BuyUpgrade(player, UpgradeName, isBuyMax)
  end
end

function Local.sendUpgrade(player: Player, UpgradeName: string, Upgrade: {Level: number, Maxed: boolean})
  local UpgradeBuff = Local.calculateCurrentBuff(player, UpgradeName, Upgrade.Level)
  if UpgradeBuff == -1 then return end

  UpgradeEvent:FireClient(player, {
    Name = UpgradeName,
    Level = Upgrade.Level,
    MaxLevel = UpgradeConfig[UpgradeName].MaxLevel,
    Buff = UpgradeBuff,
    Cost = Local.getCost(UpgradeName, Upgrade.Level),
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
function Public.SyncAll(player: Player, data: { Upgrades: { [string]: { Level: number, Maxed: boolean } } })
  for UpgradeName in pairs(UpgradeConfig) do
    Local.sendUpgrade(player, UpgradeName, data.Upgrades[UpgradeName])
  end
end

function Local.calculateCurrentBuff(player: Player, UpgradeName: string, UpgradeLevel: number): number
  local UpgradeConf = UpgradeConfig[UpgradeName]
  if not UpgradeConf then return -1 end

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
