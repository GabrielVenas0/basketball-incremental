--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LayersConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("LayersConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local LayersEvent = RemoteManager.GetEvent("LayersEvent")

local state: LayersConfig.State? = nil

local Local = {}
local Public = {}

function Public.Init()
  LayersEvent.OnClientEvent:Connect(Local.onState)
end

function Public.Start()
  LayersEvent:FireServer("Sync")
end

-- Esqueleto: só guarda o estado; a UI entra aqui
function Local.onState(newState: LayersConfig.State)
  state = newState
end

return Public
