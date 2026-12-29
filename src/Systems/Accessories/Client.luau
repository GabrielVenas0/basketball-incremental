--!strict
-- Bolsas e coleção de acessórios. O visual fica no Studio, em MainHUD.Modals:
--   BagsModal.Bags.<GymBag|ProBag>: Icon, Odds e Button (só aparece a bolsa do pedestal usado)
--   BagsModal.Reveal: Icon, Title, Rarity, Bonus e Close (o resultado, por cima dos cards)
--   InventoryModal.Pages.Gear (chamada de gearModal aqui): Grid.<id> com Icon, Count e Stroke, e
--   Info com os detalhes do último tocado. As abas são do controller Inventory
-- No mapa, cada bolsa tem um pedestal com a tag Bag_Pedestal (ver AccessoriesConfig)
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local AccessoriesConfig = require(ReplicatedStorage:WaitForChild("AccessoriesConfig"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local AccessoriesEvent = RemoteManager.GetEvent("AccessoriesEvent")
local player = Players.LocalPlayer

local GUI_TIMEOUT = 15
local SHAKE_TIME = 0.9
local REPLY_TIMEOUT = 3
local COLOR_OPEN = Color3.fromRGB(46, 185, 95)
local COLOR_OFF = Color3.fromRGB(22, 28, 52)
local COLOR_LINE = Color3.fromRGB(56, 70, 122)
local COLOR_EQUIPPED = Color3.fromRGB(255, 140, 45)
local LOCKED = Color3.fromRGB(8, 12, 28)

local Local = {}
local Public = {}

local state: AccessoriesConfig.State = { Owned = {}, Equipped = {} }
local bagsModal: any = nil
local gearModal: any = nil
local shoot: NumberValue? = nil
local opening = false -- entre o pedido e o fim da animação
local openedBag = ""

function Public.Init()
  AccessoriesEvent.OnClientEvent:Connect(function(received, result)
    state = received
    if result then
      Local.reveal(result)
    elseif not bagsModal or not bagsModal.Reveal.Visible then
      opening = false -- pedido recusado
    end
    Local.render()
  end)
end

function Public.Start()
  local hud = player:WaitForChild("PlayerGui"):WaitForChild("MainHUD")
  local modals = hud:WaitForChild("Modals")
  bagsModal = modals:WaitForChild("BagsModal", GUI_TIMEOUT)
  local inventory = modals:WaitForChild("InventoryModal", GUI_TIMEOUT)
  gearModal = inventory and inventory:WaitForChild("Pages"):WaitForChild("Gear", GUI_TIMEOUT)
  if not (bagsModal and gearModal) then
    warn("Accessories: falta BagsModal ou InventoryModal.Pages.Gear no MainHUD")
    return
  end

  (require :: any)(hud:WaitForChild("FitModal"))(bagsModal)
  Local.bindBags()
  Local.bindGear()
  Local.bindPedestals(hud:WaitForChild("OpenModal") :: BindableEvent)

  shoot = player:WaitForChild("leaderstats"):WaitForChild("Shoot") :: NumberValue
  assert(shoot).Changed:Connect(Local.renderBags)
  player:GetAttributeChangedSignal("Rebirths"):Connect(Local.renderBags)
  player:GetAttributeChangedSignal("PaidRandomRestricted"):Connect(Local.renderBags)

  AccessoriesEvent:FireServer("Sync")
  Local.render()
end

function Local.setIcon(icon: any, image: string, color: Color3?)
  icon.Image = image
  icon.ImageColor3 = color or Color3.new(1, 1, 1)
  local fallback = icon:FindFirstChild("Fallback")
  if fallback then fallback.Visible = image == "" end
end

local function formatPercent(value: number): string
  return (string.format("%.3f", value):gsub("%.?0+$", "")) .. "%"
end

local function formatBonus(slotName: string, rarityIndex: number): string
  local slot = AccessoriesConfig.Slots[slotName]
  return `+{math.round(slot.Bonuses[rarityIndex] * 100)}% {slot.StatName}`
end

function Local.bindBags()
  for name, bag in AccessoriesConfig.Bags do
    local card = bagsModal.Bags[name]
    Local.setIcon(card.Icon, bag.Icon)

    -- As chances ficam sempre à vista, ao lado do botão de abrir
    local lines = {}
    for index, chance in bag.Odds do
      if chance > 0 then
        local rarity = AccessoriesConfig.Rarities[index]
        table.insert(lines, `<font color="#{rarity.Color:ToHex()}">{rarity.Name}</font>  {formatPercent(chance)}`)
      end
    end
    card.Odds.Text = table.concat(lines, "\n")

    card.Button.Activated:Connect(function()
      if opening or not Local.canOpen(bag) then return end
      opening = true
      openedBag = name
      AccessoriesEvent:FireServer("Open", name)
      task.delay(REPLY_TIMEOUT, function()
        if not bagsModal.Reveal.Visible then opening = false end
      end)
    end)
  end
  bagsModal.Reveal.Close.Activated:Connect(function()
    bagsModal.Reveal.Visible = false
    opening = false
    Local.renderBags()
  end)
end

function Local.getBalance(currency: string): number
  if currency == "Shoot" then return if shoot then shoot.Value else 0 end
  return (player:GetAttribute(currency) or 0) :: number
end

function Local.canOpen(bag: AccessoriesConfig.Bag): boolean
  return player:GetAttribute("PaidRandomRestricted") == false and Local.getBalance(bag.Currency) >= bag.Price
end

function Local.renderBags()
  if not bagsModal then return end
  local restricted = player:GetAttribute("PaidRandomRestricted") ~= false
  for name, bag in AccessoriesConfig.Bags do
    local button = bagsModal.Bags[name].Button
    local can = Local.canOpen(bag)
    button.Text = if restricted then "NOT AVAILABLE" else `{FormatNumber(bag.Price)} {bag.Currency}`
    button.BackgroundColor3 = if can then COLOR_OPEN else COLOR_OFF
    button.AutoButtonColor = can
  end
end

-- A bolsa treme e mostra o acessório sorteado
function Local.reveal(id: string)
  local slotName, rarityIndex = AccessoriesConfig.Parse(id)
  if not slotName or not rarityIndex or not bagsModal then return end
  local slot = AccessoriesConfig.Slots[slotName]
  local rarity = AccessoriesConfig.Rarities[rarityIndex]
  local reveal = bagsModal.Reveal
  local icon = reveal.Icon

  for _, name in { "Title", "Rarity", "Bonus", "Close" } do
    reveal[name].Visible = false
  end
  local bag = AccessoriesConfig.Bags[openedBag]
  Local.setIcon(icon, if bag then bag.Icon else "")
  reveal.UIStroke.Color = COLOR_LINE
  reveal.Visible = true

  local size = icon.Size
  local shake = TweenService:Create(icon, TweenInfo.new(0.07, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 12 })
  icon.Rotation = -12
  shake:Play()
  task.wait(SHAKE_TIME)
  shake:Cancel()
  icon.Rotation = 0

  Local.setIcon(icon, slot.Icon, rarity.Color)
  reveal.Title.Text = slot.DisplayName
  reveal.Rarity.Text = rarity.Name
  reveal.Rarity.TextColor3 = rarity.Color
  reveal.Bonus.Text = formatBonus(slotName, rarityIndex) .. (if state.Equipped[slotName] == id then "  •  Equipped!" else "")
  reveal.UIStroke.Color = rarity.Color
  icon.Size = UDim2.fromOffset(size.X.Offset * 0.4, size.Y.Offset * 0.4)
  TweenService:Create(icon, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = size }):Play()
  for _, name in { "Title", "Rarity", "Bonus", "Close" } do
    reveal[name].Visible = true
  end
end

function Local.bindGear()
  for _, slotName in AccessoriesConfig.SlotOrder do
    for rarityIndex in AccessoriesConfig.Rarities do
      local id = AccessoriesConfig.GetId(slotName, rarityIndex)
      gearModal.Grid[id].Activated:Connect(function()
        Local.showInfo(slotName, rarityIndex)
        if (state.Owned[id] or 0) > 0 then AccessoriesEvent:FireServer("Equip", id) end
      end)
    end
  end
end

function Local.showInfo(slotName: string, rarityIndex: number)
  local rarity = AccessoriesConfig.Rarities[rarityIndex]
  local name = AccessoriesConfig.Slots[slotName].DisplayName
  gearModal.Info.Text = `<font color="#{rarity.Color:ToHex()}">{rarity.Name} {name}</font>: {formatBonus(slotName, rarityIndex)}`
end

function Local.renderGear()
  if not gearModal then return end
  for _, slotName in AccessoriesConfig.SlotOrder do
    for rarityIndex, rarity in AccessoriesConfig.Rarities do
      local id = AccessoriesConfig.GetId(slotName, rarityIndex)
      local cell = gearModal.Grid[id]
      local count = state.Owned[id] or 0
      Local.setIcon(cell.Icon, AccessoriesConfig.Slots[slotName].Icon, if count > 0 then rarity.Color else LOCKED)
      cell.Count.Text = if count > 1 then "x" .. count else ""
      cell.UIStroke.Color = if state.Equipped[slotName] == id then COLOR_EQUIPPED else COLOR_LINE
      cell.UIStroke.Thickness = if state.Equipped[slotName] == id then 4 else 1.5
    end
  end
end

function Local.render()
  Local.renderBags()
  Local.renderGear()
end

-- Escutar o serviço, e não cada prompt, cobre pedestais que entram e saem pelo streaming
function Local.bindPedestals(openModal: BindableEvent)
  ProximityPromptService.PromptTriggered:Connect(function(prompt)
    local pedestal = prompt:FindFirstAncestorWhichIsA("Model")
    if not pedestal or not pedestal:HasTag(AccessoriesConfig.PEDESTAL_TAG) then return end
    local bagName = pedestal:GetAttribute("Bag") :: any
    if opening or not AccessoriesConfig.Bags[bagName] then return end
    Local.showBag(bagName)
    openModal:Fire("BagsModal")
  end)
end

function Local.showBag(bagName: string)
  local bag = AccessoriesConfig.Bags[bagName]
  bagsModal.Header.Title.Text = bag.DisplayName
  Local.setIcon(bagsModal.Header.Icon, bag.Icon)
  for name in AccessoriesConfig.Bags do
    bagsModal.Bags[name].Visible = name == bagName
  end
end

return Public
