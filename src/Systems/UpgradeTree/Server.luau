--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Services = ServerScriptService.Services
local DataStoreManager = require(Services.DataStoreManager)
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Esqueleto: falta a compra dos nós. Os bônus deles entram por Multipliers.Set(player, "UpgradeTree", ...)
-- Cliente -> servidor: ("Sync"). Servidor -> cliente: UpgradeTreeConfig.State
local UpgradeTreeEvent = RemoteManager.GetEvent("UpgradeTreeEvent")

local REQUEST_COOLDOWN = 0.2
local nextRequestAt: { [Player]: number } = {}

local Local = {}
local Public = {}

function Public.Init()
  UpgradeTreeEvent.OnServerEvent:Connect(Local.onRequest)
  DataStoreManager.OnLoaded(function(player)
    local data = DataStoreManager.GetData(player)
    if data then Local.send(player, data) end
  end)
  Players.PlayerRemoving:Connect(function(player)
    nextRequestAt[player] = nil
  end)
end

function Local.onRequest(player: Player, action: any)
  local now = os.clock()
  if now < (nextRequestAt[player] or 0) then return end
  nextRequestAt[player] = now + REQUEST_COOLDOWN

  -- Com o perfil ainda carregando, OnLoaded envia o estado
  local data = DataStoreManager.GetData(player)
  if not data then return end

  if action == "Sync" then Local.send(player, data) end
end

function Local.send(player: Player, data: any)
  UpgradeTreeEvent:FireClient(player, { Owned = data.UpgradeTree.Owned })
end

return Public
