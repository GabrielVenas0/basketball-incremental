--!strict
-- Painel de chances das cestas (exigência do Roblox para itens aleatórios pagos).
-- Aparece antes de comprar com Robux um item que aumenta a sorte (passe, drink ou bundle). Para o upgrade ShootLuck, as chances ficam no menu
-- Profile (feito no Studio), que precisa estar acessível antes da compra.
-- Os números vêm de ShotConfig.GetOdds, a mesma regra do sorteio no servidor
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShotConfig = require(ReplicatedStorage:WaitForChild("ShotConfig"))
local Configs = ReplicatedStorage:WaitForChild("Configs")
local DrinksConfig = require(ReplicatedStorage:WaitForChild("DrinksConfig"))
local MonetizationConfig = require(Configs:WaitForChild("MonetizationConfig"))

local player = Players.LocalPlayer

local FONT = Enum.Font.FredokaOne
local COLOR_PANEL = Color3.fromRGB(40, 48, 62)
local COLOR_GREEN = Color3.fromRGB(39, 174, 96)
local COLOR_GREY = Color3.fromRGB(110, 118, 130)
local NAMES = { Normal = "Normal", Perfeita = "Perfect", Epica = "Epic", Lendaria = "Legendary", Mitica = "Mythic" }

local Local = {}
local Public = {}

local panel: Frame? = nil
local grid: Frame
local note: TextLabel
local buyButton: TextButton
local onConfirm: (() -> ())? = nil
local boost: MonetizationConfig.LuckBoost? = nil

local function create(className: string, props: { [string]: any }, parent: Instance): any
  local instance = Instance.new(className)
  for key, value in props do
    (instance :: any)[key] = value
  end
  instance.Parent = parent
  return instance
end

local function newText(parent: Instance, text: string, props: { [string]: any }): TextLabel
  local label = create("TextLabel", {
    BackgroundTransparency = 1,
    Font = FONT,
    Text = text,
    TextColor3 = Color3.new(1, 1, 1),
    TextScaled = true,
  }, parent)
  for key, value in props do
    (label :: any)[key] = value
  end
  create("UITextSizeConstraint", { MaxTextSize = 18 }, label)
  return label
end

local function newButton(parent: Instance, text: string, color: Color3, props: { [string]: any }): TextButton
  local button = create("TextButton", {
    BackgroundColor3 = color,
    Font = FONT,
    Text = text,
    TextSize = 18,
    TextColor3 = Color3.new(1, 1, 1),
  }, parent)
  for key, value in props do
    (button :: any)[key] = value
  end
  create("UICorner", { CornerRadius = UDim.new(0, 8) }, button)
  return button
end

-- Até 4 casas, sem zeros sobrando: 94.75, 0.011
local function formatPercent(value: number): string
  local text = string.format("%.4f", value)
  text = string.gsub(text, "0+$", "")
  text = string.gsub(text, "%.$", "")
  return text .. "%"
end

function Local.build()
  if panel then return end

  -- DeviceSafeInsets centraliza na tela inteira, sem o deslocamento da barra do Roblox
  local gui = create("ScreenGui", {
    Name = "LuckOddsGui",
    ResetOnSpawn = false,
    DisplayOrder = 10,
    ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
  }, player:WaitForChild("PlayerGui"))

  local frame = create("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromScale(0.92, 0.7),
    BackgroundColor3 = COLOR_PANEL,
    Visible = false,
  }, gui)
  create("UICorner", { CornerRadius = UDim.new(0, 12) }, frame)
  create("UISizeConstraint", { MaxSize = Vector2.new(560, 380) }, frame)

  newText(frame, "Basket odds per shot", { Position = UDim2.fromScale(0.03, 0.03), Size = UDim2.fromScale(0.94, 0.09) })
  grid = create("Frame", {
    Position = UDim2.fromScale(0.03, 0.14),
    Size = UDim2.fromScale(0.94, 0.48),
    BackgroundTransparency = 1,
  }, frame)
  note = newText(frame, "", {
    Position = UDim2.fromScale(0.03, 0.63),
    Size = UDim2.fromScale(0.94, 0.2),
    TextWrapped = true,
  })

  buyButton = newButton(frame, "Buy", COLOR_GREEN, {
    Position = UDim2.fromScale(0.52, 0.85),
    Size = UDim2.fromScale(0.45, 0.12),
  })
  buyButton.Activated:Connect(function()
    local confirm = onConfirm
    Local.close()
    if confirm then confirm() end
  end)
  newButton(frame, "Close", COLOR_GREY, {
    Position = UDim2.fromScale(0.03, 0.85),
    Size = UDim2.fromScale(0.45, 0.12),
  }).Activated:Connect(Local.close)

  panel = frame
end

function Local.close()
  onConfirm = nil
  if panel then panel.Visible = false end
end

function Local.render()
  if not panel or not panel.Visible then return end

  local restricted = player:GetAttribute("PaidRandomRestricted") ~= false
  local luck = (player:GetAttribute("Luck") or 1) :: number
  local rareValue = (player:GetAttribute("RareValue") or 1) :: number

  -- Colunas: a chance atual e a chance com o item. Entre drinks de sorte vale só o mais forte
  local columns = { { title = "Now", luck = luck } }
  local activeDrink = (player:GetAttribute("DrinkLuck") or 1) :: number
  if boost and not restricted then
    local boosted = if boost.IsDrink
      then luck / activeDrink * math.max(activeDrink, boost.Multiplier)
      else luck * boost.Multiplier
    table.insert(columns, { title = "With " .. boost.Name, luck = boosted })
  end

  grid:ClearAllChildren()
  local rows = ShotConfig.GetOdds(luck)
  local rowHeight = 1 / (#rows + 1)
  local nameWidth = 0.32
  local columnWidth = (1 - nameWidth) / #columns

  local function cell(text: string, x: number, width: number, row: number)
    newText(grid, text, {
      Position = UDim2.fromScale(x, row * rowHeight),
      Size = UDim2.fromScale(width - 0.01, rowHeight * 0.9),
    })
  end

  cell("Basket (value)", 0, nameWidth, 0)
  for row, outcome in rows do
    local value = if outcome.name == "Normal" then 1 else outcome.multiplier * rareValue
    cell(`{NAMES[outcome.name]} ({value}x)`, 0, nameWidth, row)
  end
  for index, column in columns do
    local x = nameWidth + (index - 1) * columnWidth
    cell(column.title, x, columnWidth, 0)
    for row, outcome in ShotConfig.GetOdds(column.luck) do
      cell(formatPercent(outcome.percent), x, columnWidth, row)
    end
  end

  local gift = `One time per player: shot #{ShotConfig.WELCOME_GIFT_SHOT} is a guaranteed Legendary (unless it rolls Mythic).`
  if restricted or not boost then
    note.Text = "Luck boosts are not available for your account. " .. gift
  else
    local duration = if boost.IsDrink then ` for {DrinksConfig.DURATION // 60} minutes per drink` else ""
    note.Text = `{boost.Name} multiplies your rare basket odds by {boost.Multiplier}{duration}. {gift}`
    if boost.IsDrink and activeDrink > boost.Multiplier then
      note.Text = `Your active drink is stronger: {boost.Name} only starts when it ends. ` .. note.Text
    end
  end
  buyButton.Visible = onConfirm ~= nil and not restricted
end

-- Mostra as chances com e sem o item; o botão de compra chama `confirm`
function Public.Show(newBoost: MonetizationConfig.LuckBoost, confirm: () -> ())
  Local.build()
  boost = newBoost
  onConfirm = confirm
  assert(panel).Visible = true
  Local.render()
end

function Public.Init()
  Local.build()
  -- As chances mudam com upgrades, passes e Rebirth: atualiza com o painel aberto
  for _, attribute in { "PaidRandomRestricted", "Luck", "DrinkLuck", "RareValue" } do
    player:GetAttributeChangedSignal(attribute):Connect(Local.render)
  end
end

return Public
