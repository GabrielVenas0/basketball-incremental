--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Services = ServerScriptService.Services
local DataStoreManager = require(Services.DataStoreManager)
local LayersConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("LayersConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Guarda a camada liberada. O bloqueio do arremesso fica em Shoot, e o portão, no cliente. Faltam as máquinas;
-- bônus permanentes de uma camada entram por Multipliers.Set(player, "Layers", ...)
-- Cliente -> servidor: ("Sync"). Servidor -> cliente: LayersConfig.State
local LayersEvent = RemoteManager.GetEvent("LayersEvent")

local REQUEST_COOLDOWN = 0.2
local nextRequestAt: { [Player]: number } = {}

local Local = {}
local Public = {}

function Public.Init()
  LayersEvent.OnServerEvent:Connect(Local.onRequest)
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

function Public.IsUnlocked(player: Player, layer: number): boolean
  local data = DataStoreManager.GetData(player)
  return data ~= nil and layer <= data.Layers.Unlocked
end

-- Libera a próxima camada; é o que Bosses chama na vitória. Não pula camadas nem bloqueia de novo as antigas.
-- Retorna true se a camada está liberada no fim
function Public.Unlock(player: Player, layer: number): boolean
  local data = DataStoreManager.GetData(player)
  if not data then return false end
  if layer <= data.Layers.Unlocked then return true end
  if layer ~= data.Layers.Unlocked + 1 or not LayersConfig.Layers[layer] then return false end

  data.Layers.Unlocked = layer
  Local.send(player, data)
  return true
end

function Local.send(player: Player, data: any)
  LayersEvent:FireClient(player, { Unlocked = data.Layers.Unlocked })
end

return Public
