--!strict
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataStoreManager = require(ServerScriptService.Services.DataStoreManager) 
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local Local = {}
local Public = {}

function Public.Init()

end

function Public.GiveShoot(player: Player)
  local data = DataStoreManager.GetData(player)
  if not data then return end

  data.leaderstats.Shoot += data.Stats.ShootValue
  local leaderstats = player:FindFirstChild("leaderstats")
  if leaderstats then
    local shootVal = leaderstats:FindFirstChild("Shoot")
    if shootVal then
      shootVal.Value = data.leaderstats.Shoot
    end
  end
end

function Public.RemoveShoot(player: Player, amount: number)
  local data = DataStoreManager.GetData(player)
  if not data then return end

  data.leaderstats.Shoot -= amount
  local leaderstats = player:FindFirstChild("leaderstats")
  if leaderstats then
    local shootVal = leaderstats:FindFirstChild("Shoot")
    if shootVal then
      shootVal.Value = data.leaderstats.Shoot
    end
  end
end

return Public