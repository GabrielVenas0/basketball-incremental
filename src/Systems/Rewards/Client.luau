--!strict
-- Modais de Playtime Rewards e Daily Rewards, feitos no Studio em MainHUD.Modals:
--   PlaytimeModal e DailyModal: Footer (TextLabel) e Cards com Reward1..Reward7
--   (cada card: Amount, Icon, Dim e Button)
-- Os botões ficam em MainHUD.CurrenciesFrame.RewardButtons (abertos pelo ModalController do Studio)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RewardsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RewardsConfig"))
local DrinksConfig = require(ReplicatedStorage:WaitForChild("DrinksConfig"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local RewardsEvent = RemoteManager.GetEvent("RewardsEvent")
local player = Players.LocalPlayer

local COLOR_CLAIM = Color3.fromRGB(46, 185, 95)
local COLOR_WAIT = Color3.fromRGB(22, 28, 52)
local COLOR_CLAIMED = Color3.fromRGB(56, 70, 122)
local GUI_TIMEOUT = 15

local Local = {}
local Public = {}

local state: RewardsConfig.State? = nil
local receivedAt = 0
local askedReset = false
local playtimeModal: any = nil
local dailyModal: any = nil
local buttons: any = nil

function Public.Init()
  RewardsEvent.OnClientEvent:Connect(function(received)
    state = received
    receivedAt = os.clock()
    askedReset = false
    Local.render()
  end)
end

function Public.Start()
  local hud = player:WaitForChild("PlayerGui"):WaitForChild("MainHUD")
  local modals = hud:WaitForChild("Modals")
  playtimeModal = modals:WaitForChild("PlaytimeModal", GUI_TIMEOUT)
  dailyModal = modals:WaitForChild("DailyModal", GUI_TIMEOUT)
  buttons = hud:WaitForChild("CurrenciesFrame"):WaitForChild("RewardButtons", GUI_TIMEOUT)
  if not (playtimeModal and dailyModal and buttons) then
    warn("Rewards: falta PlaytimeModal, DailyModal ou RewardButtons no MainHUD")
    return
  end

  local fitModal = (require :: any)(hud:WaitForChild("FitModal"))
  Local.bindModal(fitModal, playtimeModal, RewardsConfig.Playtime, "Playtime")
  Local.bindModal(fitModal, dailyModal, RewardsConfig.Daily, "Daily")

  RewardsEvent:FireServer("Sync")
  while true do
    Local.render()
    task.wait(1)
  end
end

function Local.bindModal(fitModal: any, modal: any, rewards: { RewardsConfig.Reward }, action: string)
  fitModal(modal)
  for index, reward in rewards do
    local card = modal.Cards["Reward" .. index]
    local drink = if reward.Drink then DrinksConfig.Drinks[reward.Drink] else nil
    if drink then
      card.Icon.Image = drink.Icon
      card.BackgroundColor3 = drink.Color
      card.UIStroke.Color = drink.Color:Lerp(Color3.new(1, 1, 1), 0.5)
    end
    card.Button.Activated:Connect(function()
      if Local.isReady(action, index) then RewardsEvent:FireServer(action, index) end
    end)
  end
  -- Os valores crescem com os upgrades: atualiza ao abrir
  modal:GetPropertyChangedSignal("Visible"):Connect(function()
    if modal.Visible then RewardsEvent:FireServer("Sync") end
  end)
end

-- Segundos da sessão, contando desde a última resposta do servidor
function Local.getPlayed(): number
  return if state then state.Playtime.Seconds + os.clock() - receivedAt else 0
end

function Local.getResetIn(): number
  return if state then math.max(0, state.ResetIn - (os.clock() - receivedAt)) else 0
end

function Local.isReady(action: string, index: number): boolean
  if not state then return false end
  if action == "Daily" then
    return state.Daily.CanClaim and state.Daily.Next == index
  end
  local minutes = RewardsConfig.Playtime[index].Minutes or 0
  return not state.Playtime.Claimed[tostring(index)] and Local.getPlayed() >= minutes * 60
end

local function formatClock(seconds: number): string
  local total = math.ceil(seconds)
  local hours, minutes = total // 3600, total // 60 % 60
  if hours > 0 then return string.format("%d:%02d:%02d", hours, minutes, total % 60) end
  return string.format("%d:%02d", minutes, total % 60)
end

local function renderCard(card: any, reward: RewardsConfig.Reward, amount: number, claimed: boolean, ready: boolean, waitText: string)
  local drink = if reward.Drink then DrinksConfig.Drinks[reward.Drink] else nil
  local unit = if reward.Currency == "Shoot" then "Shoot" elseif amount == 1 then "Rebirth" else "Rebirths"
  card.Amount.Text = if drink then `{amount}x {drink.DisplayName}` else `+{FormatNumber(amount)} {unit}`
  card.Dim.Visible = claimed
  card.Button.Text = if claimed then "CLAIMED!" elseif ready then "CLAIM!" else waitText
  card.Button.BackgroundColor3 = if claimed then COLOR_CLAIMED elseif ready then COLOR_CLAIM else COLOR_WAIT
  card.Button.Active = ready
  card.Button.AutoButtonColor = ready
end

function Local.render()
  local current = state
  if not current or not buttons then return end

  local resetIn = Local.getResetIn()
  if resetIn <= 0 and not askedReset then
    askedReset = true
    -- Espalha os pedidos e deixa o relógio do servidor passar da virada
    task.delay(1 + math.random() * 3, function()
      RewardsEvent:FireServer("Sync")
    end)
  end

  local played = Local.getPlayed()
  local playtimeReady, dailyReady = false, false

  for index, reward in RewardsConfig.Playtime do
    local claimed = current.Playtime.Claimed[tostring(index)] == true
    local ready = Local.isReady("Playtime", index)
    playtimeReady = playtimeReady or ready
    renderCard(playtimeModal.Cards["Reward" .. index], reward, current.Playtime.Amounts[index], claimed, ready,
      formatClock(math.max(0, (reward.Minutes or 0) * 60 - played)))
  end
  playtimeModal.Footer.Text = `New rewards in <font color="#FF8C2D">{formatClock(resetIn)}</font>`

  for index, reward in RewardsConfig.Daily do
    local ready = Local.isReady("Daily", index)
    dailyReady = dailyReady or ready
    local isNext = index == current.Daily.Next
    renderCard(dailyModal.Cards["Reward" .. index], reward, current.Daily.Amounts[index], index < current.Daily.Next, ready,
      if isNext then formatClock(resetIn) else "Day " .. index)
  end
  dailyModal.Footer.Text = if current.Daily.CanClaim
    then "Your reward is ready!"
    else `Next reward in <font color="#FF8C2D">{formatClock(resetIn)}</font>`

  buttons.PlaytimeButton.Badge.Visible = playtimeReady
  buttons.DailyButton.Badge.Visible = dailyReady
end

return Public
