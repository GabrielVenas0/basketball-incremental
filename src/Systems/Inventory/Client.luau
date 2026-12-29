--!strict
-- Abas do inventário (a mochila do HUD), feito no Studio em MainHUD.Modals.InventoryModal:
--   Tabs.<Gear|Drinks>: botão de cada aba; Pages.<Gear|Drinks>: o conteúdo
-- O que cada página mostra é dos controllers Accessories e Drinks
local Players = game:GetService("Players")

local GUI_TIMEOUT = 15
local TABS_WIDTH = 72 -- as abas ficam presas à esquerda do modal, como na loja
local DEFAULT_TAB = "Gear"
local COLOR_SELECTED = Color3.fromRGB(255, 140, 45)
local COLOR_TAB = Color3.fromRGB(22, 28, 52)
local COLOR_LINE = Color3.fromRGB(80, 90, 130)

local player = Players.LocalPlayer

local Local = {}
local Public = {}

local modal: any = nil

function Public.Start()
  local hud = player:WaitForChild("PlayerGui"):WaitForChild("MainHUD")
  modal = hud:WaitForChild("Modals"):WaitForChild("InventoryModal", GUI_TIMEOUT)
  if not modal then
    warn("Inventory: falta InventoryModal no MainHUD")
    return
  end

  (require :: any)(hud:WaitForChild("FitModal"))(modal, TABS_WIDTH)
  for _, tab in modal:WaitForChild("Tabs"):GetChildren() do
    if tab:IsA("GuiButton") then
      tab.Activated:Connect(function() Local.select(tab.Name) end)
    end
  end
  Local.select(DEFAULT_TAB)
end

function Local.select(name: string)
  for _, page in modal.Pages:GetChildren() do
    page.Visible = page.Name == name
  end
  for _, tab in modal.Tabs:GetChildren() do
    if tab:IsA("GuiButton") then
      local selected = tab.Name == name
      tab.BackgroundColor3 = if selected then COLOR_SELECTED else COLOR_TAB
      ;(tab :: any).UIStroke.Color = if selected then Color3.new(1, 1, 1) else COLOR_LINE
    end
  end
end

return Public
