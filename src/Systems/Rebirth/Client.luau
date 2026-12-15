--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local RebirthConfig = require(ReplicatedStorage:WaitForChild("RebirthConfig"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))

local RebirthEvent = RemoteManager.GetEvent("RebirthEvent")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

local FONT = Enum.Font.FredokaOne
local COLOR_PANEL = Color3.fromRGB(40, 48, 62)
local COLOR_GREEN = Color3.fromRGB(39, 174, 96)
local COLOR_RED = Color3.fromRGB(192, 57, 43)
local COLOR_DISABLED = Color3.fromRGB(110, 118, 130)

local Local = {}
local Public = {}

local shoot: NumberValue? = nil
local ui: { [string]: any } = {}

local function create(className: string, props: { [string]: any }, parent: Instance): any
  local instance = Instance.new(className)
  for key, value in props do
    (instance :: any)[key] = value
  end
  instance.Parent = parent
  return instance
end

local function addRoundedLook(target: GuiObject, radius: number)
  create("UICorner", { CornerRadius = UDim.new(0, radius) }, target)
end

local function newLabel(parent: Instance, name: string, height: number, textSize: number): TextLabel
  local label = create("TextLabel", {
    Name = name,
    Size = UDim2.new(1, 0, 0, height),
    BackgroundTransparency = 1,
    Font = FONT,
    TextSize = textSize,
    TextColor3 = Color3.new(1, 1, 1),
    TextWrapped = true,
  }, parent)
  create("UIStroke", { Thickness = 1.5 }, label)
  return label
end

local function newButton(parent: Instance, name: string, text: string, color: Color3): TextButton
  local button = create("TextButton", {
    Name = name,
    Size = UDim2.new(1, 0, 0, 36),
    BackgroundColor3 = color,
    Font = FONT,
    Text = text,
    TextSize = 20,
    TextColor3 = Color3.new(1, 1, 1),
    AutoButtonColor = true,
  }, parent)
  addRoundedLook(button, 8)
  create("UIStroke", { Thickness = 1.5 }, button)
  return button
end

local function newList(parent: Instance)
  create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, parent)
  create("UIPadding", {
    PaddingTop = UDim.new(0, 10),
    PaddingBottom = UDim.new(0, 10),
    PaddingLeft = UDim.new(0, 10),
    PaddingRight = UDim.new(0, 10),
  }, parent)
end

-- UI feita por script para não depender do Studio; dá para trocar depois sem mexer na lógica
function Local.buildUI()
  local gui = create("ScreenGui", { Name = "RebirthGui", ResetOnSpawn = false }, PlayerGui)

  local panel = create("Frame", {
    Name = "Panel",
    AnchorPoint = Vector2.new(0, 0.5),
    Position = UDim2.new(0, 12, 0.5, 0),
    Size = UDim2.fromOffset(190, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundColor3 = COLOR_PANEL,
  }, gui)
  addRoundedLook(panel, 12)
  newList(panel)

  ui.rebirthsLabel = newLabel(panel, "Rebirths", 24, 22)
  ui.gainLabel = newLabel(panel, "Gain", 20, 16)
  ui.rebirthButton = newButton(panel, "RebirthButton", "Rebirth", COLOR_GREEN)

  local confirm = create("Frame", {
    Name = "Confirm",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(300, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundColor3 = COLOR_PANEL,
    Visible = false,
    ZIndex = 5,
  }, gui)
  addRoundedLook(confirm, 12)
  newList(confirm)

  local message = newLabel(confirm, "Message", 0, 20)
  message.AutomaticSize = Enum.AutomaticSize.Y
  ui.confirmFrame = confirm
  ui.messageLabel = message
  ui.confirmButton = newButton(confirm, "Yes", "Confirm", COLOR_GREEN)
  ui.cancelButton = newButton(confirm, "No", "Cancel", COLOR_RED)
end

function Local.getGain(): number
  if not shoot then return 0 end
  return RebirthConfig.GetGain(shoot.Value)
end

function Local.refresh()
  local gain = Local.getGain()
  local rebirths = player:GetAttribute("Rebirths") or 0

  ui.rebirthsLabel.Text = "Rebirths: " .. FormatNumber(rebirths)

  if gain > 0 then
    ui.gainLabel.Text = "+" .. FormatNumber(gain) .. (if gain == 1 then " Rebirth" else " Rebirths")
    ui.rebirthButton.BackgroundColor3 = COLOR_GREEN
    ui.rebirthButton.AutoButtonColor = true
  else
    ui.gainLabel.Text = "Need " .. FormatNumber(RebirthConfig.SHOOT_PER_REBIRTH) .. " Shoot"
    ui.rebirthButton.BackgroundColor3 = COLOR_DISABLED
    ui.rebirthButton.AutoButtonColor = false
    ui.confirmFrame.Visible = false
  end

  if ui.confirmFrame.Visible then
    Local.updateMessage(gain)
  end
end

function Local.updateMessage(gain: number)
  ui.messageLabel.Text = "Rebirth for +" .. FormatNumber(gain) .. (if gain == 1 then " Rebirth" else " Rebirths")
    .. "?\nYou will lose all your Shoot and upgrades."
end

function Public.Init()
  Local.buildUI()
  Local.refresh()

  ui.rebirthButton.Activated:Connect(function()
    local gain = Local.getGain()
    if gain < 1 then return end

    Local.updateMessage(gain)
    ui.confirmFrame.Visible = true
  end)

  ui.cancelButton.Activated:Connect(function()
    ui.confirmFrame.Visible = false
  end)

  ui.confirmButton.Activated:Connect(function()
    ui.confirmFrame.Visible = false
    if Local.getGain() < 1 then return end

    -- O servidor valida de novo e calcula o ganho pelo saldo real dele
    RebirthEvent:FireServer()
  end)

  player:GetAttributeChangedSignal("Rebirths"):Connect(Local.refresh)
end

-- O saldo de Shoot é replicado pelo leaderstats, que só existe depois do perfil carregar
function Public.Start()
  local leaderstats = player:WaitForChild("leaderstats")
  shoot = leaderstats:WaitForChild("Shoot") :: NumberValue

  shoot.Changed:Connect(Local.refresh)
  Local.refresh()
end

return Public
