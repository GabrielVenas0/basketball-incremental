--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))
local Odds = require(script.Parent:WaitForChild("Odds"))

local UpgradeEvent = RemoteManager.GetEvent("UpgradeEvent")
local UpgradeSyncEvent = RemoteManager.GetEvent("UpgradeSyncEvent")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

-- Boards de upgrade: cada um é um SurfaceGui com um Frame que guarda um card por upgrade
local BOARD_NAMES = { "ShootUpgrades", "RebirthUpgrades" }
local Frames: { Instance } = {}

do
  local SurfaceGuis = PlayerGui:WaitForChild("SurfaceGuis")
  for _, boardName in ipairs(BOARD_NAMES) do
    local board = SurfaceGuis:WaitForChild(boardName, 10)
    local boardFrame = if board then board:WaitForChild("Frame", 10) else nil
    if boardFrame then
      table.insert(Frames, boardFrame)
    else
      warn("Board de upgrades não encontrado em SurfaceGuis: " .. boardName)
    end
  end
end

local Local = {}
local Public = {}

local UPGRADE_BUTTON_TAG = "Upgrade_Button"
local UpgradeButtons = CollectionService:GetTagged(UPGRADE_BUTTON_TAG)
local cooldownButtons = {}

function Public.Init()
  for _, button in ipairs(UpgradeButtons) do
    local UpgradeName = button.Parent.Name

    button.MouseButton1Click:Connect(function()
      if cooldownButtons[button] then return end
      cooldownButtons[button] = true

      local isBuyMax = button.Name ~= "Buy"
      local function buy()
        UpgradeEvent:FireServer(UpgradeName, isBuyMax)
      end

      -- Sorte muda as chances: mostra os números antes de gastar
      if UpgradeName == "ShootLuck" then
        Odds.Show(if isBuyMax then "Buy Max" else "Buy", buy)
      else
        buy()
      end

      cooldownButtons[button] = false
    end)
  end

  UpgradeEvent.OnClientEvent:Connect(Local.updateUpgradeUI)
  UpgradeSyncEvent:FireServer()
end

type UpgradeInfo = {
  Name: string,
  Level: number,
  MaxLevel: number,
  Buff: number,
  NextBuff: number?, -- só nos upgrades de Rebirth: mostra "atual > próximo"
  Cost: number,
  Currency: string,
  IsPercent: boolean?,
  Maxed: boolean,
  Restricted: boolean? -- item aleatório pago indisponível na região do jogador
}

local function setText(frame: Instance, labelName: string, text: string)
  local label = frame:FindFirstChild(labelName)
  if label and label:IsA("TextLabel") then
    label.Text = text
  end
end

local function setButtons(frame: Instance, enabled: boolean)
  for _, button: any in ipairs(UpgradeButtons) do
    if button.Parent == frame then
      button.Active = enabled
      button.Visible = enabled
    end
  end
end

function Local.updateUpgradeUI(Upgrade: UpgradeInfo)
  for _, boardFrame in ipairs(Frames) do
    local frame = boardFrame:FindFirstChild(Upgrade.Name)
    if frame then
      Local.renderCard(frame, Upgrade)
    end
  end
end

local function formatBuff(value: number, isPercent: boolean?): string
  if isPercent then
    return tostring(math.round(value * 100)) .. "%"
  end
  return tostring(value)
end

function Local.renderCard(frame: Instance, Upgrade: UpgradeInfo)
  local buffText = formatBuff(Upgrade.Buff, Upgrade.IsPercent)
  if Upgrade.NextBuff then
    buffText = buffText .. " > " .. formatBuff(Upgrade.NextBuff, Upgrade.IsPercent)
  end

  if Upgrade.Restricted then
    setText(frame, "Level", "UNAVAILABLE")
    setText(frame, "Cost", "Not available for your account")
    setText(frame, "CurrentBuff", formatBuff(1, Upgrade.IsPercent))
    setButtons(frame, false)
    return
  end

  if Upgrade.Maxed then
    setText(frame, "Level", "MAXED")
    setText(frame, "Cost", "MAXED")
    setText(frame, "CurrentBuff", formatBuff(Upgrade.Buff, Upgrade.IsPercent))
    setButtons(frame, false)
    return
  end

  -- Depois de um Rebirth o upgrade deixa de estar no máximo: os botões voltam
  setButtons(frame, true)

  setText(frame, "Level", "Level: " .. tostring(Upgrade.Level) .. "/" .. tostring(Upgrade.MaxLevel))
  setText(frame, "Cost", "Cost: " .. FormatNumber(Upgrade.Cost) .. " " .. Upgrade.Currency)
  setText(frame, "CurrentBuff", buffText)
end

return Public