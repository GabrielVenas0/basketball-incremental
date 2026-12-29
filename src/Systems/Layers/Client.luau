--!strict
-- Portões das camadas: abrem só para quem já liberou. A colisão é local; quem impede o arremesso numa camada
-- bloqueada é o servidor (Shoot)
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LayersConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("LayersConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local LayersEvent = RemoteManager.GetEvent("LayersEvent")

local state: LayersConfig.State? = nil

local Local = {}
local Public = {}

function Public.Init()
  LayersEvent.OnClientEvent:Connect(function(received)
    state = received
    for _, gate in CollectionService:GetTagged(LayersConfig.GATE_TAG) do
      Local.renderGate(gate)
    end
  end)
  -- Com streaming, o portão pode voltar fechado: abre de novo
  CollectionService:GetInstanceAddedSignal(LayersConfig.GATE_TAG):Connect(Local.renderGate)
end

function Public.Start()
  LayersEvent:FireServer("Sync")
end

function Local.renderGate(gate: Instance)
  local layer = gate:GetAttribute("Layer")
  if not state or type(layer) ~= "number" or state.Unlocked < layer or not gate:IsA("BasePart") then return end
  gate.CanCollide = false
  gate.Transparency = 1
  local gui = gate:FindFirstChildWhichIsA("SurfaceGui")
  if gui then gui.Enabled = false end
end

return Public
