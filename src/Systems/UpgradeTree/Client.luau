--!strict
-- Placas da árvore. O visual fica no Studio, em Workspace.Map.UpgradeTree: cada placa (tag UpgradeTree_Plate,
-- atributo Node) tem Gui.<Title|Effect|Status> e um ProximityPrompt. Textos e cores vêm daqui
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local UpgradeTreeConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("UpgradeTreeConfig"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local UpgradeTreeEvent = RemoteManager.GetEvent("UpgradeTreeEvent")
local player = Players.LocalPlayer

local PIECES_TIMEOUT = 10
local COLOR_OWNED = Color3.fromRGB(46, 185, 95)
local COLOR_READY = Color3.fromRGB(245, 125, 30)
local COLOR_POOR = Color3.fromRGB(56, 70, 122)
local COLOR_LOCKED = Color3.fromRGB(30, 36, 70)

local state: UpgradeTreeConfig.State? = nil
local shoot: NumberValue? = nil

local Local = {}
local Public = {}

function Public.Init()
  UpgradeTreeEvent.OnClientEvent:Connect(function(received)
    state = received
    Local.render()
  end)
  -- Com streaming, as placas entram e saem conforme o jogador anda
  CollectionService:GetInstanceAddedSignal(UpgradeTreeConfig.PLATE_TAG):Connect(function(plate)
    task.spawn(Local.renderPlate, plate)
  end)
  ProximityPromptService.PromptTriggered:Connect(function(prompt)
    local plate = prompt.Parent
    if plate and plate:HasTag(UpgradeTreeConfig.PLATE_TAG) then
      UpgradeTreeEvent:FireServer("Buy", plate:GetAttribute("Node"))
    end
  end)
end

function Public.Start()
  UpgradeTreeEvent:FireServer("Sync")
  Local.render()

  player:GetAttributeChangedSignal("Rebirths"):Connect(Local.render)
  player:GetAttributeChangedSignal("PaidRandomRestricted"):Connect(Local.render)
  local value = player:WaitForChild("leaderstats"):WaitForChild("Shoot") :: NumberValue
  shoot = value
  value.Changed:Connect(Local.render)
  Local.render()
end

function Local.render()
  for _, plate in CollectionService:GetTagged(UpgradeTreeConfig.PLATE_TAG) do
    task.spawn(Local.renderPlate, plate)
  end
end

function Local.renderPlate(plate: any)
  if not plate:IsDescendantOf(Workspace) then return end
  local nodeName = plate:GetAttribute("Node")
  local node = UpgradeTreeConfig.Nodes[nodeName]
  local gui = plate:WaitForChild("Gui", PIECES_TIMEOUT)
  local prompt = plate:WaitForChild("ProximityPrompt", PIECES_TIMEOUT)
  if not (node and gui and prompt) then
    warn(`UpgradeTree: {plate:GetFullName()} sem Gui, ProximityPrompt ou um nó válido no atributo "Node"`)
    return
  end
  for _, name in { "Title", "Effect", "Status" } do
    if not gui:WaitForChild(name, PIECES_TIMEOUT) then
      warn(`UpgradeTree: falta {name} em {gui:GetFullName()}`)
      return
    end
  end

  gui.Title.Text = node.DisplayName
  local restricted = player:GetAttribute("PaidRandomRestricted") ~= false
  gui.Effect.Text = if restricted and node.RestrictedEffect then node.RestrictedEffect else node.Effect
  prompt.ObjectText = node.DisplayName
  prompt.ActionText = "Buy"

  local owned = if state then state.Owned else {}
  local balance = if node.Currency == "Shoot"
    then (if shoot then shoot.Value else 0)
    else (player:GetAttribute(node.Currency) or 0) :: number
  local canBuy = false
  if not state then
    gui.Status.Text = "..."
    plate.Color = COLOR_LOCKED
  elseif owned[nodeName] then
    gui.Status.Text = "OWNED"
    plate.Color = COLOR_OWNED
  elseif not UpgradeTreeConfig.IsAvailable(owned, nodeName) then
    gui.Status.Text = "LOCKED"
    plate.Color = COLOR_LOCKED
  else
    canBuy = balance >= node.Cost
    gui.Status.Text = `{FormatNumber(node.Cost)} {node.Currency}`
    plate.Color = if canBuy then COLOR_READY else COLOR_POOR
  end
  prompt.Enabled = canBuy
end

return Public
