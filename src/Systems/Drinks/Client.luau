--!strict
-- Inventário de Energy Drinks e buffs ativos no HUD, feitos no Studio em MainHUD:
--   Modals.DrinksModal.Cards.<nome do drink>: Icon, Count, Status e Button
--   ActiveDrinks.<Shoot|Luck|Rebirth>: Icon, Multiplier e Time
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DrinksConfig = require(ReplicatedStorage:WaitForChild("DrinksConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local DrinksEvent = RemoteManager.GetEvent("DrinksEvent")
local player = Players.LocalPlayer

local COLOR_USE = Color3.fromRGB(46, 185, 95)
local COLOR_EMPTY = Color3.fromRGB(22, 28, 52)
local GUI_TIMEOUT = 15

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
  modal = hud:WaitForChild("Modals"):WaitForChild("DrinksModal", GUI_TIMEOUT)
  activeFrame = hud:WaitForChild("ActiveDrinks", GUI_TIMEOUT)
  if not (modal and activeFrame) then
    warn("Drinks: falta DrinksModal ou ActiveDrinks no MainHUD")
    return
  end

  (require :: any)(hud:WaitForChild("FitModal"))(modal)
  for name, drink in DrinksConfig.Drinks do
    local card = modal.Cards[name]
    card.Icon.Image = drink.Icon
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
      chip.Icon.Image = drink.Icon
      chip.Multiplier.Text = `{drink.Multiplier}x {buff}`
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
