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
local BUTTON_NAME = "RebirthButton" -- TextButton que faz o Rebirth na hora, sem confirmação
local AMOUNT_NAME = "RebirthAmount" -- TextLabel que mostra "0 (+0)"
local MISSING_BOARD_DELAY = 15

local COLOR_DISABLED = Color3.fromRGB(110, 118, 130)

local Local = {}
local Public = {}

local shoot: NumberValue? = nil
local rebirthButton: TextButton? = nil
local amountLabel: TextLabel? = nil
local activeColor = COLOR_DISABLED

-- Liga o botão e o texto do board. O PlayerGui pode recriar o board quando o personagem renasce,
-- então isto roda para cada peça que aparece
function Local.bindPiece(instance: Instance)
  if instance.Name ~= BUTTON_NAME and instance.Name ~= AMOUNT_NAME then return end
  if not instance:FindFirstAncestor(BOARD_NAME) then return end

  if instance.Name == BUTTON_NAME and instance:IsA("TextButton") then
    if instance == rebirthButton then return end
    rebirthButton = instance
    activeColor = instance.BackgroundColor3
    instance.Activated:Connect(function()
      -- O servidor valida de novo e calcula o ganho pelo saldo real dele
      if Local.getGain() >= 1 then RebirthEvent:FireServer() end
    end)
  elseif instance.Name == AMOUNT_NAME and instance:IsA("TextLabel") then
    amountLabel = instance
  end
  Local.refresh()
end

function Local.getGain(): number
  if not shoot then return 0 end

  local multiplier = (player:GetAttribute("RebirthMultiplier") or 1) :: number
  local drink = (player:GetAttribute("DrinkRebirth") or 1) :: number
  local gear = (player:GetAttribute("GearRebirth") or 1) :: number
  local bonus = (player:GetAttribute("BonusRebirth") or 1) :: number
  return RebirthConfig.GetGain(shoot.Value, multiplier * drink * gear * bonus)
end

function Local.refresh()
  local gain = Local.getGain()
  local rebirths = (player:GetAttribute("Rebirths") or 0) :: number

  if amountLabel then
    amountLabel.Text = FormatNumber(rebirths) .. " (+" .. FormatNumber(gain) .. ")"
  end

  if rebirthButton then
    rebirthButton.BackgroundColor3 = if gain > 0 then activeColor else COLOR_DISABLED
  end
end

function Public.Init()
  PlayerGui.DescendantAdded:Connect(Local.bindPiece)
  for _, instance in PlayerGui:GetDescendants() do
    Local.bindPiece(instance)
  end

  player:GetAttributeChangedSignal("Rebirths"):Connect(Local.refresh)
  player:GetAttributeChangedSignal("RebirthMultiplier"):Connect(Local.refresh)
  player:GetAttributeChangedSignal("DrinkRebirth"):Connect(Local.refresh)
  player:GetAttributeChangedSignal("GearRebirth"):Connect(Local.refresh)
  player:GetAttributeChangedSignal("BonusRebirth"):Connect(Local.refresh)

  task.delay(MISSING_BOARD_DELAY, function()
    if not rebirthButton then warn(`{BOARD_NAME}: falta um TextButton chamado {BUTTON_NAME}`) end
    if not amountLabel then warn(`{BOARD_NAME}: falta um TextLabel chamado {AMOUNT_NAME}`) end
  end)
end

-- O saldo de Shoot é replicado pelo leaderstats, que só existe depois do perfil carregar
function Public.Start()
  local leaderstats = player:WaitForChild("leaderstats")
  local value = leaderstats:WaitForChild("Shoot") :: NumberValue
  shoot = value

  value.Changed:Connect(Local.refresh)
  Local.refresh()
end

return Public
