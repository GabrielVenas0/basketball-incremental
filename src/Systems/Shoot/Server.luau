--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local UpgradeConfig = require(ReplicatedStorage.Configs.UpgradeConfig)
local DataStoreManager = require(ServerScriptService.Services.DataStoreManager) 
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local Currency = require(ServerScriptService.Services.Currency)
local ShotConfig = require(ReplicatedStorage:WaitForChild("ShotConfig"))

local ShootEvent = RemoteManager.GetEvent("ShootEvent")

local ShootZone = Workspace:WaitForChild("ShootZone")

local basket = Workspace:WaitForChild("Basket") :: BasePart

local zonePos = ShootZone.Position
local zoneSize = ShootZone.Size

-- Folga para variação de latência, sem aumentar a taxa média de arremessos
local JITTER_TOLERANCE = 0.1
local nextShotAt: { [Player]: number } = {}

local Local = {}
local Public = {}

function Public.Init()
  ShootEvent.OnServerEvent:Connect(Local.Shoot)
  Players.PlayerRemoving:Connect(function(player)
    nextShotAt[player] = nil
  end)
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
  local now = os.clock()
  local allowedAt = nextShotAt[player] or now
  if now < allowedAt - JITTER_TOLERANCE then return end

  local onZone, playerPos = Local.onZone(player)
  if not onZone then return end
  if not DataStoreManager.GetData(player) then return end

  nextShotAt[player] = math.max(now, allowedAt) + ShotConfig.COOLDOWN

  -- O servidor paga sozinho quando a bola chegaria na cesta
  local _, flightTime = ShotConfig.GetFlightTimes(playerPos.Y, basket.Position.Y)
  task.delay(flightTime, Local.GiveShoot, player)

  ShootEvent:FireClient(player, playerPos)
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