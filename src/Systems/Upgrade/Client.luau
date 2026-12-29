--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local UpgradeConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("UpgradeConfig"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))

local UpgradeEvent = RemoteManager.GetEvent("UpgradeEvent")
local UpgradeSyncEvent = RemoteManager.GetEvent("UpgradeSyncEvent")

local player = Players.LocalPlayer
local PlayerGui = player:WaitForChild("PlayerGui")

-- Boards de upgrade: cada um é um SurfaceGui com um Frame que guarda um card por upgrade.
-- O nome do card é o nome do upgrade no UpgradeConfig
local BOARD_NAMES = { "ShootUpgrades", "RebirthUpgrades" }
local UPGRADE_BUTTON_TAG = "Upgrade_Button"
local MISSING_CARD_DELAY = 15
local COLOR_OFF = Color3.fromRGB(16, 20, 42) -- fundo do "Buy 1" sem saldo

type UpgradeInfo = {
  Name: string,
  Level: number,
  MaxLevel: number,
  Buff: number,
  NextBuff: number?, -- upgrades de Rebirth e sorte: mostra "atual > próximo"
  Cost: number,
  Currency: string,
  IsPercent: boolean?,
  Maxed: boolean,
  Restricted: boolean? -- item aleatório pago indisponível na região do jogador
}

-- Último estado de cada upgrade, para redesenhar cards recriados
local lastInfo: { [string]: UpgradeInfo } = {}
-- Se o saldo dava para comprar no último desenho; evita redesenhar a cada cesta
local lastAffordable: { [string]: boolean } = {}
local shoot: NumberValue? = nil

local Local = {}
local Public = {}

function Public.Init()
  -- O PlayerGui pode recriar os boards quando o personagem renasce: os botões são ligados conforme
  -- aparecem, e os cards são procurados na hora de desenhar
  CollectionService:GetInstanceAddedSignal(UPGRADE_BUTTON_TAG):Connect(Local.bindButton)
  for _, button in CollectionService:GetTagged(UPGRADE_BUTTON_TAG) do
    Local.bindButton(button)
  end

  UpgradeEvent.OnClientEvent:Connect(Local.updateUpgradeUI)
  UpgradeSyncEvent:FireServer()
  task.delay(MISSING_CARD_DELAY, Local.warnMissingCards)
end

-- O destaque dos botões depende do saldo; o leaderstats só existe depois do perfil carregar
function Public.Start()
  player:GetAttributeChangedSignal("Rebirths"):Connect(Local.refreshAffordable)
  local value = player:WaitForChild("leaderstats"):WaitForChild("Shoot") :: NumberValue
  shoot = value
  value.Changed:Connect(Local.refreshAffordable)
  Local.refreshAffordable()
end

function Local.canAfford(Upgrade: UpgradeInfo): boolean
  local balance = if Upgrade.Currency == "Shoot"
    then (if shoot then shoot.Value else 0)
    else (player:GetAttribute(Upgrade.Currency) or 0) :: number
  return balance >= Upgrade.Cost
end

function Local.refreshAffordable()
  for UpgradeName, info in lastInfo do
    if Local.canAfford(info) ~= lastAffordable[UpgradeName] then
      Local.updateUpgradeUI(info)
    end
  end
end

function Local.bindButton(button: Instance)
  -- A tag também existe no original, dentro do StarterGui
  if not button:IsA("GuiButton") or not button:IsDescendantOf(PlayerGui) then return end
  local card = button.Parent :: Instance
  local UpgradeName = card.Name

  button.MouseButton1Click:Connect(function()
    local current = lastInfo[UpgradeName]
    if not current or not Local.canAfford(current) then return end
    UpgradeEvent:FireServer(UpgradeName, button.Name ~= "Buy")
  end)

  local info = lastInfo[UpgradeName]
  if info then Local.renderCard(card, info) end
end

function Local.findCards(UpgradeName: string): { Instance }
  local cards = {}
  local surfaceGuis = PlayerGui:FindFirstChild("SurfaceGuis")
  for _, boardName in BOARD_NAMES do
    local board = surfaceGuis and surfaceGuis:FindFirstChild(boardName)
    local boardFrame = board and board:FindFirstChild("Frame")
    local card = boardFrame and boardFrame:FindFirstChild(UpgradeName)
    if card then table.insert(cards, card) end
  end
  return cards
end

function Local.warnMissingCards()
  for UpgradeName in UpgradeConfig do
    if #Local.findCards(UpgradeName) == 0 then
      warn(`Upgrade "{UpgradeName}" sem card: crie um com esse nome em SurfaceGuis (ShootUpgrades ou RebirthUpgrades)`)
    end
  end
end

local function setText(frame: Instance, labelName: string, text: string)
  local label = frame:FindFirstChild(labelName)
  if label and label:IsA("TextLabel") then
    label.Text = text
  end
end

-- Só o "Buy 1" com saldo fica preenchido, com a cor da borda do próprio botão. Sem saldo, os dois apagam
local function setButtons(frame: Instance, visible: boolean, affordable: boolean)
  for _, button in frame:GetChildren() do
    if button:IsA("TextButton") and button:HasTag(UPGRADE_BUTTON_TAG) then
      button.Active = visible and affordable
      button.AutoButtonColor = affordable
      button.Visible = visible
      button.TextTransparency = if affordable then 0 else 0.55
      for _, stroke in button:GetChildren() do
        if stroke:IsA("UIStroke") and stroke.ApplyStrokeMode == Enum.ApplyStrokeMode.Border then
          stroke.Transparency = if affordable then 0 else 0.7
          if button.Name == "Buy" then
            button.BackgroundColor3 = if affordable then stroke.Color else COLOR_OFF
          end
        end
      end
    end
  end
end

function Local.updateUpgradeUI(Upgrade: UpgradeInfo)
  lastInfo[Upgrade.Name] = Upgrade
  lastAffordable[Upgrade.Name] = Local.canAfford(Upgrade)
  for _, card in Local.findCards(Upgrade.Name) do
    Local.renderCard(card, Upgrade)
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
    setButtons(frame, false, false)
    return
  end

  if Upgrade.Maxed then
    setText(frame, "Level", "MAXED")
    setText(frame, "Cost", "MAXED")
    setText(frame, "CurrentBuff", formatBuff(Upgrade.Buff, Upgrade.IsPercent))
    setButtons(frame, false, false)
    return
  end

  -- Depois de um Rebirth o upgrade deixa de estar no máximo: os botões voltam
  setButtons(frame, true, Local.canAfford(Upgrade))

  setText(frame, "Level", "Level: " .. tostring(Upgrade.Level) .. "/" .. tostring(Upgrade.MaxLevel))
  setText(frame, "Cost", "Cost: " .. FormatNumber(Upgrade.Cost) .. " " .. Upgrade.Currency)
  setText(frame, "CurrentBuff", buffText)
end

return Public