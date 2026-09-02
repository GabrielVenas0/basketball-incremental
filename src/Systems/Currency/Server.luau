--!strict
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataStoreManager = require(ServerScriptService.Services.DataStoreManager) 
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local Local = {}
local Public = {}

function Public.Init()

end

function Public.Add(player: Player, currency: string, amount: number)
  local data = DataStoreManager.GetData(player)
  if not data then return end

  data.leaderstats[currency] += amount
  local leaderstats = player:FindFirstChild("leaderstats")
  if leaderstats then
    local lsCurrency = leaderstats:FindFirstChild(currency) :: NumberValue
    if lsCurrency then
      lsCurrency.Value = data.leaderstats[currency]
    end
  end
end

function Public.Remove(player: Player, currency: string, amount: number)
  local data = DataStoreManager.GetData(player)
  if not data then return end

  data.leaderstats[currency] -= amount
  local leaderstats = player:FindFirstChild("leaderstats")
  if leaderstats then
    local lsCurrency = leaderstats:FindFirstChild(currency) :: NumberValue
    if lsCurrency then
      lsCurrency.Value = data.leaderstats[currency]
    end
  end
end

return Public