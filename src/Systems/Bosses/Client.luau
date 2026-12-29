--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("BossesConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local BossesEvent = RemoteManager.GetEvent("BossesEvent")

local state: BossesConfig.State? = nil

local Local = {}
local Public = {}

function Public.Init()
  BossesEvent.OnClientEvent:Connect(Local.onState)
end

function Public.Start()
  BossesEvent:FireServer("Sync")
end

-- Esqueleto: só guarda o estado; a UI entra aqui
function Local.onState(newState: BossesConfig.State)
  state = newState
end

return Public
