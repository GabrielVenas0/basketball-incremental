--!strict
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local MonetizationConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("MonetizationConfig"))

local Odds = require(script.Parent:WaitForChild("Odds"))

local SyncEvent = RemoteManager.GetEvent("MonetizationSyncEvent")
local PromptEvent = RemoteManager.GetEvent("MonetizationPromptEvent")

-- Qualquer botão (GuiButton) com esta tag e o atributo "Item" (nome no MonetizationConfig) abre a compra.
-- O atributo "Owned" do botão fica true quando o jogador já tem o item, para a UI esconder ou estilizar.
-- "Unavailable" fica true quando o item não pode ser vendido a este jogador
local BUTTON_TAG = "Monetization_Button"
local CLICK_COOLDOWN = 1

type Snapshot = {
  Owned: { [string]: boolean },
  PaidRandomRestricted: boolean,
}

local owned: { [string]: boolean } = {}
-- Começa restrito: itens aleatórios pagos só aparecem depois do servidor confirmar
local paidRandomRestricted = true
local nextClickAt: { [GuiButton]: number } = {}
local changed = Instance.new("BindableEvent")

local Local = {}
local Public = {}

-- Dispara quando a posse dos itens muda (para HUD ou loja reagirem)
Public.Changed = changed.Event

function Public.Init()
  SyncEvent.OnClientEvent:Connect(Local.onSnapshot)

  for _, button in CollectionService:GetTagged(BUTTON_TAG) do
    Local.bindButton(button)
  end
  CollectionService:GetInstanceAddedSignal(BUTTON_TAG):Connect(Local.bindButton)

  SyncEvent:FireServer()
end

function Public.Owns(itemName: string): boolean
  return owned[itemName] == true
end

-- Itens com chance aleatória paga (ex.: Luck) não podem ser oferecidos quando for true
function Public.IsPaidRandomRestricted(): boolean
  return paidRandomRestricted
end

-- O servidor valida tudo (posse, restrição de região) antes de abrir a compra
function Public.Prompt(itemName: string)
  -- Item que muda chances: o painel aparece antes da compra
  if Local.isPaidRandom(itemName) then
    if paidRandomRestricted then return end
    Odds.Show("Buy", function()
      PromptEvent:FireServer(itemName)
    end)
    return
  end
  PromptEvent:FireServer(itemName)
end

function Local.isPaidRandom(itemName: string): boolean
  local pass = MonetizationConfig.GamePasses[itemName]
  return pass ~= nil and pass.Effects ~= nil and pass.Effects.LuckMultiplier ~= nil
end

function Local.onSnapshot(snapshot: Snapshot)
  owned = snapshot.Owned
  paidRandomRestricted = snapshot.PaidRandomRestricted

  for _, button in CollectionService:GetTagged(BUTTON_TAG) do
    Local.refreshButton(button)
  end
  changed:Fire()
end

function Local.refreshButton(button: Instance)
  local itemName = button:GetAttribute("Item")
  if type(itemName) == "string" then
    button:SetAttribute("Owned", owned[itemName] == true)

    local item: any = MonetizationConfig.GamePasses[itemName] or MonetizationConfig.DevProducts[itemName]
    local disabled = item ~= nil and item.Disabled == true
    button:SetAttribute("Unavailable", disabled or (paidRandomRestricted and Local.isPaidRandom(itemName)))
  end
end

function Local.bindButton(button: Instance)
  if not button:IsA("GuiButton") then
    warn("Monetization_Button precisa ser um botão: " .. button:GetFullName())
    return
  end

  local itemName = button:GetAttribute("Item")
  if type(itemName) ~= "string"
    or not (MonetizationConfig.GamePasses[itemName] or MonetizationConfig.DevProducts[itemName]) then
    warn("Monetization_Button sem atributo Item válido: " .. button:GetFullName())
    return
  end

  Local.refreshButton(button)
  button.MouseButton1Click:Connect(function()
    local now = os.clock()
    if now < (nextClickAt[button] or 0) then return end
    nextClickAt[button] = now + CLICK_COOLDOWN

    Public.Prompt(itemName)
  end)
end

return Public
