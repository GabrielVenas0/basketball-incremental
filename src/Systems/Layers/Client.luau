--!strict
-- Portões e máquinas de arremesso das camadas, feitos no Studio:
--   Portão (tag Layer_Gate): abre só para quem já liberou a camada. A colisão é local; quem impede o arremesso
--   numa camada bloqueada é o servidor (Shoot)
--   Máquina (Model com a tag Shot_Machine): Prompt com Sign.<Title|Status> e ProximityPrompt
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LayersConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("LayersConfig"))
local ShotConfig = require(ReplicatedStorage:WaitForChild("ShotConfig"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local Shoot = require(script.Parent:WaitForChild("Shoot"))

local LayersEvent = RemoteManager.GetEvent("LayersEvent")
local player = Players.LocalPlayer

local PIECES_TIMEOUT = 10
local BALL_INTERVAL = 1.5 -- segundos entre duas bolas de cada máquina (só visual)
local BALL_DISTANCE = 160 -- de mais longe, as máquinas não desenham bolas

local state: LayersConfig.State? = nil
local shoot: NumberValue? = nil

local Local = {}
local Public = {}

function Public.Init()
  LayersEvent.OnClientEvent:Connect(function(received)
    state = received
    for _, gate in CollectionService:GetTagged(LayersConfig.GATE_TAG) do
      Local.renderGate(gate)
    end
    Local.renderMachines()
  end)
  -- Com streaming, as peças saem e voltam como estão no servidor: desenha de novo
  CollectionService:GetInstanceAddedSignal(LayersConfig.GATE_TAG):Connect(Local.renderGate)
  CollectionService:GetInstanceAddedSignal(LayersConfig.MACHINE_TAG):Connect(function(model)
    task.spawn(Local.renderMachine, model)
  end)
  ProximityPromptService.PromptTriggered:Connect(function(prompt)
    local model = prompt:FindFirstAncestorWhichIsA("Model")
    if model and model:HasTag(LayersConfig.MACHINE_TAG) then
      LayersEvent:FireServer("Buy", model:GetAttribute("Machine"))
    end
  end)
end

function Public.Start()
  LayersEvent:FireServer("Sync")
  task.spawn(Local.animateMachines)

  player:GetAttributeChangedSignal("Rebirths"):Connect(Local.renderMachines)
  local value = player:WaitForChild("leaderstats"):WaitForChild("Shoot") :: NumberValue
  shoot = value
  value.Changed:Connect(Local.renderMachines)
  Local.renderMachines()
end

function Local.renderGate(gate: Instance)
  local layer = gate:GetAttribute("Layer")
  if not state or type(layer) ~= "number" or state.Unlocked < layer or not gate:IsA("BasePart") then return end
  gate.CanCollide = false
  gate.Transparency = 1
  local gui = gate:FindFirstChildWhichIsA("SurfaceGui")
  if gui then gui.Enabled = false end
end

function Local.renderMachines()
  for _, model in CollectionService:GetTagged(LayersConfig.MACHINE_TAG) do
    task.spawn(Local.renderMachine, model)
  end
end

function Local.renderMachine(model: any)
  if not model:IsDescendantOf(Workspace) then return end
  local name = model:GetAttribute("Machine")
  local machine = LayersConfig.Machines[name]
  local piece = model:WaitForChild("Prompt", PIECES_TIMEOUT)
  local prompt = piece and piece:WaitForChild("ProximityPrompt", PIECES_TIMEOUT)
  local sign = piece and piece:WaitForChild("Sign", PIECES_TIMEOUT)
  local title = sign and sign:WaitForChild("Title", PIECES_TIMEOUT)
  local status = sign and sign:WaitForChild("Status", PIECES_TIMEOUT)
  if not (machine and prompt and title and status) then
    warn(`Layers: {model:GetFullName()} sem Prompt completo ou uma máquina válida no atributo "Machine"`)
    return
  end

  local balance = if machine.Currency == "Shoot"
    then (if shoot then shoot.Value else 0)
    else (player:GetAttribute(machine.Currency) or 0) :: number
  local owned = state ~= nil and state.Machines[name] == true
  local effect = `+{math.round(machine.Share * 100)}% auto Shoot`
  title.Text = machine.DisplayName
  status.Text = if owned then `ON: {effect}` else `{effect}: {FormatNumber(machine.Cost)} {machine.Currency}`
  prompt.ObjectText = machine.DisplayName
  prompt.ActionText = "Buy"
  prompt.Enabled = state ~= nil and not owned and state.Unlocked >= machine.Layer and balance >= machine.Cost
end

-- Bolas das máquinas compradas. O pagamento é do servidor e não depende disto
function Local.animateMachines()
  while true do
    task.wait(BALL_INTERVAL)
    local camera = Workspace.CurrentCamera
    if not state or not camera or player:GetAttribute("FewerBalls") == true then continue end
    for _, model in CollectionService:GetTagged(LayersConfig.MACHINE_TAG) do
      local name = model:GetAttribute("Machine") :: any
      local machine = LayersConfig.Machines[name]
      if not machine or not state.Machines[name] or not model:IsDescendantOf(Workspace) then continue end
      local barrel = model:FindFirstChild("Barrel")
      local basket = ShotConfig.GetBasket(machine.Layer)
      if barrel and barrel:IsA("BasePart") and basket
        and (barrel.Position - camera.CFrame.Position).Magnitude <= BALL_DISTANCE then
        Shoot.LaunchBall(barrel.Position, basket)
      end
    end
  end
end

return Public
