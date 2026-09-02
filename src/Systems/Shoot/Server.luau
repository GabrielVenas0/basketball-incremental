--!strict
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local UpgradeConfig = require(ReplicatedStorage.Configs.UpgradeConfig)
local DataStoreManager = require(ServerScriptService.Services.DataStoreManager) 
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local Currency = require(ServerScriptService.Services.Currency)

local ShootEvent = RemoteManager.GetEvent("ShootEvent")
local BasketEvent = RemoteManager.GetEvent("BasketEvent")

local ShootZone = Workspace:WaitForChild("ShootZone")

local zonePos = ShootZone.Position
local zoneSize = ShootZone.Size

local Local = {}
local Public = {}

function Public.Init()
  ShootEvent.OnServerEvent:Connect(Local.Shoot)
  BasketEvent.OnServerEvent:Connect(Local.GiveShoot)
end

function Local.onZone(player: Player): (boolean, Vector3)
  local character = player.Character
  if not character then return false, Vector3.zero end
  
  local HumanoidRootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart
  if not HumanoidRootPart then return false, Vector3.zero end
  local playerPos = HumanoidRootPart.Position

  local insideX = math.abs(playerPos.X - zonePos.X) <= (zoneSize.X / 2)
  local insideY = math.abs(playerPos.Y - zonePos.Y) <= (zoneSize.Y / 2)
  local insideZ = math.abs(playerPos.Z - zonePos.Z) <= (zoneSize.Z / 2)
  
  return insideX and insideY and insideZ, playerPos
end

function Local.Shoot(player: Player)
  local onZone, playerPos = Local.onZone(player)
  if onZone then
    ShootEvent:FireClient(player, playerPos)
  end
end

function Local.GiveShoot(player: Player)
  local amount = Local.calculateShootValue(player)
  if amount == -1 then return end
  Currency.Add(player, "Shoot", amount)
end

function Local.calculateShootValue(player: Player): number
  local data = DataStoreManager.GetData(player)
  if not data then return -1 end

  local UpgradeConf = UpgradeConfig.ShootValue
  if not UpgradeConf then return -1 end

  local shootValue = UpgradeConf.BaseValue + (UpgradeConf.Increment * data.Upgrades.ShootValue.Level)

  return shootValue
end

return Public