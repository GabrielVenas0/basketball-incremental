--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local RebirthConfig = require(ReplicatedStorage:WaitForChild("RebirthConfig"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))

local RebirthEvent = RemoteManager.GetEvent("RebirthEvent")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

-- Nomes esperados dentro do SurfaceGui SurfaceGuis.RebirthBoard (feito no Studio)
local BOARD_NAME = "RebirthBoard"
local BUTTON_NAME = "RebirthButton" -- TextButton que pede o Rebirth
local AMOUNT_NAME = "RebirthAmount" -- TextLabel que mostra "0 (+0)"

local FONT = Enum.Font.FredokaOne
local COLOR_PANEL = Color3.fromRGB(40, 48, 62)
local COLOR_GREEN = Color3.fromRGB(39, 174, 96)
local COLOR_RED = Color3.fromRGB(192, 57, 43)
local COLOR_DISABLED = Color3.fromRGB(110, 118, 130)

local Local = {}
local Public = {}

local shoot: NumberValue? = nil
local rebirthButton: TextButton? = nil
local amountLabel: TextLabel? = nil
local ui: { [string]: any } = {}

local function create(className: string, props: { [string]: any }, parent: Instance): any
  local instance = Instance.new(className)
  for key, value in props do
    (instance :: any)[key] = value
  end
  instance.Parent = parent
  return instance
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
  }, parent)
  create("UICorner", { CornerRadius = UDim.new(0, 8) }, button)
  create("UIStroke", { Thickness = 1.5 }, button)
  return button
end

-- A janela de confirmação é feita por script: o board do Studio não tem uma
function Local.buildConfirm()
  local gui = create("ScreenGui", { Name = "RebirthConfirmGui", ResetOnSpawn = false }, PlayerGui)

  local confirm = create("Frame", {
    Name = "Confirm",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(300, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundColor3 = COLOR_PANEL,
    Visible = false,
  }, gui)
  create("UICorner", { CornerRadius = UDim.new(0, 12) }, confirm)
  create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, confirm)
  create("UIPadding", {
    PaddingTop = UDim.new(0, 10),
    PaddingBottom = UDim.new(0, 10),
    PaddingLeft = UDim.new(0, 10),
    PaddingRight = UDim.new(0, 10),
  }, confirm)

  local message = newLabel(confirm, "Message", 0, 20)
  message.AutomaticSize = Enum.AutomaticSize.Y

  ui.confirmFrame = confirm
  ui.messageLabel = message
  ui.confirmButton = newButton(confirm, "Yes", "Confirm", COLOR_GREEN)
  ui.cancelButton = newButton(confirm, "No", "Cancel", COLOR_RED)
end

-- Liga o botão e o texto do board do Studio; sem eles o Rebirth não tem como ser pedido
function Local.bindBoard()
  local board = PlayerGui:WaitForChild("SurfaceGuis"):WaitForChild(BOARD_NAME, 10)
  if not board then
    warn("Board de Rebirth não encontrado em SurfaceGuis: " .. BOARD_NAME)
    return
  end

  local button = board:FindFirstChild(BUTTON_NAME, true)
  local label = board:FindFirstChild(AMOUNT_NAME, true)
  if not (button and button:IsA("TextButton")) then
    warn(`{BOARD_NAME}: falta um TextButton chamado {BUTTON_NAME}`)
    return
  end
  if not (label and label:IsA("TextLabel")) then
    warn(`{BOARD_NAME}: falta um TextLabel chamado {AMOUNT_NAME}`)
    return
  end

  rebirthButton = button
  amountLabel = label
  ui.activeColor = button.BackgroundColor3

  button.Activated:Connect(function()
    local gain = Local.getGain()
    if gain < 1 then return end

    Local.updateMessage(gain)
    ui.confirmFrame.Visible = true
  end)
end

function Local.getGain(): number
  if not shoot then return 0 end

  local multiplier = player:GetAttribute("RebirthMultiplier") or 1
  return RebirthConfig.GetGain(shoot.Value, multiplier)
end

function Local.refresh()
  local gain = Local.getGain()
  local rebirths = player:GetAttribute("Rebirths") or 0

  if amountLabel then
    amountLabel.Text = FormatNumber(rebirths) .. " (+" .. FormatNumber(gain) .. ")"
  end

  if rebirthButton then
    rebirthButton.BackgroundColor3 = if gain > 0 then ui.activeColor else COLOR_DISABLED
  end

  if gain < 1 then
    ui.confirmFrame.Visible = false
  elseif ui.confirmFrame.Visible then
    Local.updateMessage(gain)
  end
end

function Local.updateMessage(gain: number)
  ui.messageLabel.Text = "Rebirth for +" .. FormatNumber(gain) .. (if gain == 1 then " Rebirth" else " Rebirths")
    .. "?\nYou will lose all your Shoot and Shoot upgrades."
end

function Public.Init()
  Local.buildConfirm()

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
  player:GetAttributeChangedSignal("RebirthMultiplier"):Connect(Local.refresh)
end

-- O saldo de Shoot é replicado pelo leaderstats, que só existe depois do perfil carregar
function Public.Start()
  Local.bindBoard()

  local leaderstats = player:WaitForChild("leaderstats")
  shoot = leaderstats:WaitForChild("Shoot") :: NumberValue

  shoot.Changed:Connect(Local.refresh)
  Local.refresh()
end

return Public
