--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UpgradeTreeConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("UpgradeTreeConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local UpgradeTreeEvent = RemoteManager.GetEvent("UpgradeTreeEvent")

local state: UpgradeTreeConfig.State? = nil

local Local = {}
local Public = {}

function Public.Init()
  UpgradeTreeEvent.OnClientEvent:Connect(Local.onState)
end

function Public.Start()
  UpgradeTreeEvent:FireServer("Sync")
end

-- Esqueleto: só guarda o estado; a UI entra aqui
function Local.onState(newState: UpgradeTreeConfig.State)
  state = newState
end

return Public
