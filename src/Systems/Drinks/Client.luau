--!strict
-- Inventário de Energy Drinks e buffs ativos no HUD, feitos no Studio em MainHUD:
--   Modals.InventoryModal.Pages.Drinks (chamada de modal aqui): Cards.<nome do drink> com Icon, Count,
--   Status e Button. As abas são do controller Inventory
--   ActiveDrinks.<Shoot|Luck|Rebirth> (botão): Icon, Time e Info (Title e Effect)
-- Cada Icon pode ter um Fallback, mostrado enquanto o drink não tem imagem
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local DrinksConfig = require(ReplicatedStorage:WaitForChild("DrinksConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local DrinksEvent = RemoteManager.GetEvent("DrinksEvent")
local player = Players.LocalPlayer

local COLOR_USE = Color3.fromRGB(46, 185, 95)
local COLOR_EMPTY = Color3.fromRGB(22, 28, 52)
local GUI_TIMEOUT = 15
local INFO_TIME = 3 -- segundos que o card de informação fica aberto depois do toque
local TOUCH_OFFSET = 116 -- no celular, os buffs ficam à direita do direcional

local Local = {}
local Public = {}

local state: DrinksConfig.State = { Owned = {}, Active = {} }
local receivedAt = 0
local modal: any = nil
local activeFrame: any = nil

function Public.Init()
  DrinksEvent.OnClientEvent:Connect(function(received)
    state = received
    receivedAt = os.clock()
    Local.render()
  end)
end

function Public.Start()
  local hud = player:WaitForChild("PlayerGui"):WaitForChild("MainHUD")
  local inventory = hud:WaitForChild("Modals"):WaitForChild("InventoryModal", GUI_TIMEOUT)
  modal = inventory and inventory:WaitForChild("Pages"):WaitForChild("Drinks", GUI_TIMEOUT)
  activeFrame = hud:WaitForChild("ActiveDrinks", GUI_TIMEOUT)
  if not (modal and activeFrame) then
    warn("Drinks: falta InventoryModal.Pages.Drinks ou ActiveDrinks no MainHUD")
    return
  end

  for _, buff in DrinksConfig.Buffs do
    Local.bindInfo(activeFrame[buff])
  end
  local position = activeFrame.Position
  local function place()
    local offset = if Local.isTouch() then TOUCH_OFFSET else 0
    activeFrame.Position = position + UDim2.fromOffset(offset, 0)
  end
  UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(place)
  place()

  for name, drink in DrinksConfig.Drinks do
    local card = modal.Cards[name]
    Local.setIcon(card.Icon, drink)
    card.Button.Activated:Connect(function()
      if (state.Owned[name] or 0) > 0 then DrinksEvent:FireServer("Use", name) end
    end)
  end

  DrinksEvent:FireServer("Sync")
  while true do
    Local.render()
    task.wait(0.5)
  end
end

function Local.isTouch(): boolean
  return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- Nome do efeito: com o mouse em cima, ou por alguns segundos depois de um toque
function Local.bindInfo(chip: any)
  local shown = 0
  chip.MouseEnter:Connect(function()
    if not Local.isTouch() then chip.Info.Visible = true end
  end)
  chip.MouseLeave:Connect(function()
    if not Local.isTouch() then chip.Info.Visible = false end
  end)
  chip.Activated:Connect(function()
    if not Local.isTouch() then return end
    shown += 1
    local id = shown
    chip.Info.Visible = true
    task.delay(INFO_TIME, function()
      if id == shown then chip.Info.Visible = false end
    end)
  end)
end

function Local.setIcon(icon: any, drink: DrinksConfig.Drink)
  icon.Image = drink.Icon
  local fallback = icon:FindFirstChild("Fallback")
  if fallback then fallback.Visible = drink.Icon == "" end
end

local function formatClock(seconds: number): string
  local total = math.max(0, math.ceil(seconds))
  if total >= 3600 then
    return string.format("%d:%02d:%02d", total // 3600, total // 60 % 60, total % 60)
  end
  return string.format("%d:%02d", total // 60, total % 60)
end

function Local.render()
  if not (modal and activeFrame) then return end

  local current: { [string]: boolean } = {}
  for _, buff in DrinksConfig.Buffs do
    local name = DrinksConfig.GetCurrent(state.Active, buff)
    local chip = activeFrame[buff]
    chip.Visible = name ~= nil
    if name then
      local drink = DrinksConfig.Drinks[name]
      current[name] = true
      Local.setIcon(chip.Icon, drink)
      chip.Info.Title.Text = drink.DisplayName
      chip.Info.Effect.Text = `{drink.Multiplier}x {buff}`
      chip.Time.Text = formatClock(state.Active[name] - (os.clock() - receivedAt))
    end
  end

  for name in DrinksConfig.Drinks do
    local card = modal.Cards[name]
    local count = state.Owned[name] or 0
    local seconds = state.Active[name]
    card.Count.Text = "x" .. count
    card.Button.Text = if count > 0 then "DRINK!" else "EMPTY"
    card.Button.BackgroundColor3 = if count > 0 then COLOR_USE else COLOR_EMPTY
    card.Button.Active = count > 0
    card.Button.AutoButtonColor = count > 0
    card.Status.Text = if current[name] then "Active " .. formatClock(seconds - (os.clock() - receivedAt))
      elseif seconds then "Paused " .. formatClock(seconds)
      else `{DrinksConfig.DURATION // 60} min`
  end
end

return Public
