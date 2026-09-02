--!strict
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Currency = require(script.Parent.Currency)
local DataStoreManager = require(ServerScriptService.Services.DataStoreManager) 
local UpgradeConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("UpgradeConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local UpgradeEvent = RemoteManager.GetEvent("UpgradeEvent")

local Local = {}
local Public = {}

function Public.Init()
  UpgradeEvent.OnServerEvent:Connect(Public.BuyUpgrade)
end

function Public.BuyUpgrade(player: Player, UpgradeName: string, isBuyMax: boolean)
  local data = DataStoreManager.GetData(player)
  if not data then return end

  local PlayerShoot = data.leaderstats.Shoot
  local Upgrade = data.Upgrades[UpgradeName] :: {Level: number, Maxed: boolean}
  local UpgradeMaxed = Upgrade.Maxed
  if UpgradeMaxed then return end
  
  local upgradeCost = Local.currentUpgradeCost(player, UpgradeName, Upgrade.Level)
  if upgradeCost == -1 then return end 

  if PlayerShoot < upgradeCost then return end

  Currency.Remove(player, "Shoot",upgradeCost)
  data.Upgrades[UpgradeName].Level += 1
  if data.Upgrades[UpgradeName].Level >= UpgradeConfig[UpgradeName].MaxLevel then
    data.Upgrades[UpgradeName].Maxed = true 
  end

  local nextUpgradeCost = Local.calculateNextUpgradeCost(player, UpgradeName, Upgrade.Level)
  if nextUpgradeCost == -1 then return end

  data.Upgrades[UpgradeName].Cost = nextUpgradeCost

  local UpgradeBuff = Local.calculateCurrentBuff(player, UpgradeName, Upgrade.Level)
  if UpgradeBuff == -1 then return end

  local tableToClient = {
    Name = UpgradeName,
    Level = Upgrade.Level,
    MaxLevel = UpgradeConfig[UpgradeName].MaxLevel,
    Buff = UpgradeBuff,
    Cost = nextUpgradeCost,
    Maxed = Upgrade.Maxed
  }

  UpgradeEvent:FireClient(player, tableToClient)

  if isBuyMax and nextUpgradeCost <= PlayerShoot then
    Public.BuyUpgrade(player, UpgradeName, isBuyMax)
  end
end

function Local.calculateCurrentBuff(player: Player, UpgradeName: string, UpgradeLevel: number): number
  local UpgradeConf = UpgradeConfig[UpgradeName]
  if not UpgradeConf then return -1 end

  local buff = UpgradeConf.BaseValue + (UpgradeConf.Increment * UpgradeLevel)

  return buff
end

function Local.currentUpgradeCost(player: Player, UpgradeName: string, UpgradeLevel: number): number
  local UpgradeConf = UpgradeConfig[UpgradeName]
  if not UpgradeConf then return -1 end

  if UpgradeLevel == 0 then return UpgradeConf.BaseCost end

  local cost = UpgradeConf.BaseCost * (UpgradeConf.GrowthFactor * (UpgradeLevel^2))

  return cost
end

function Local.calculateNextUpgradeCost(player: Player, UpgradeName: string, UpgradeLevel: number): number
  local UpgradeConf = UpgradeConfig[UpgradeName]
  if not UpgradeConf then return -1 end

  local nextCost = UpgradeConf.BaseCost * (UpgradeConf.GrowthFactor * ((UpgradeLevel + 1)^2))

  return nextCost
end

return Public