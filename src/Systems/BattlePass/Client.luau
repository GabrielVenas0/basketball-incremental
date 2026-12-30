--!strict
-- Passe de batalha, feito no Studio em MainHUD:
--   MenuButtons.BattlePassButton: abre o modal (pelo ModalController) e tem o Badge
--   Modals.BattlePassModal: Nav.<Rewards|Quests> (com Badge), Progress (Level, Bar.Fill e Bar.XP) e Pages
--     Pages.Rewards: Premium (Lock, Owned e Buy) e Track, com um clone de Track.Template por nível
--       (Free, Node e Premium; cada card é um botão com Amount, Icon, Dim, Lock e Status)
--     Pages.Quests.<Daily|Weekly>: Reset e List, com um clone de List.Template por quest
--       (a linha é um botão com Title, Bar.Fill, Bar.Value, XP e Status)
--   QuestToast: aviso de quest concluída (Title e Detail)
local Debris = game:GetService("Debris")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Configs = ReplicatedStorage:WaitForChild("Configs")
local AccessoriesConfig = require(ReplicatedStorage:WaitForChild("AccessoriesConfig"))
local BattlePassConfig = require(Configs:WaitForChild("BattlePassConfig"))
local DrinksConfig = require(ReplicatedStorage:WaitForChild("DrinksConfig"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))
local MonetizationConfig = require(Configs:WaitForChild("MonetizationConfig"))
local RewardsConfig = require(Configs:WaitForChild("RewardsConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local BattlePassEvent = RemoteManager.GetEvent("BattlePassEvent")
local player = Players.LocalPlayer

local GUI_TIMEOUT = 15
local SYNC_INTERVAL = 1 -- com o modal aberto, para as barras andarem
local TOAST_TIME = 3.5
local TOAST_IN = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local TOAST_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local DEFAULT_PAGE = "Rewards"
local COLOR_SELECTED = Color3.fromRGB(255, 140, 45)
local COLOR_OFF = Color3.fromRGB(22, 28, 52)
local COLOR_LINE = Color3.fromRGB(80, 90, 130)
local COLOR_CLAIM = Color3.fromRGB(46, 185, 95)
local COLOR_CLAIMED = Color3.fromRGB(56, 70, 122)
local WHITE = Color3.new(1, 1, 1)
local CURRENCY_ICONS = { Shoot = "rbxassetid://129145941132925", Rebirths = "rbxassetid://72915531009427" }

local Local = {}
local Public = {}

local state: BattlePassConfig.State? = nil
local receivedAt = 0
local modal: any = nil
local hudButton: any = nil
local toast: any = nil
local toastPosition = UDim2.new()
local toastQueue: { BattlePassConfig.Completed } = {}
local toastRunning = false
local syncing = false
local columns: { any } = {}
local rows: { [string]: { any } } = { Daily = {}, Weekly = {} }

function Public.Init()
  BattlePassEvent.OnClientEvent:Connect(function(received, completed: { BattlePassConfig.Completed }?)
    state = received
    receivedAt = os.clock()
    Local.render()
    for _, quest in completed or {} do
      table.insert(toastQueue, quest)
    end
    Local.runToasts()
  end)
end

function Public.Start()
  local hud = player:WaitForChild("PlayerGui"):WaitForChild("MainHUD")
  local button = hud:WaitForChild("MenuButtons"):WaitForChild("BattlePassButton", GUI_TIMEOUT)
  local toastFrame: any = hud:WaitForChild("QuestToast", GUI_TIMEOUT)
  local frame: any = hud:WaitForChild("Modals"):WaitForChild("BattlePassModal", GUI_TIMEOUT)
  if not (button and toastFrame and frame) then
    warn("BattlePass: falta BattlePassButton, QuestToast ou BattlePassModal no MainHUD")
    return
  end

  ;(require :: any)(hud:WaitForChild("FitModal"))(frame)
  for _, tab in frame.Nav:GetChildren() do
    if tab:IsA("GuiButton") then
      tab.Activated:Connect(function() Local.select(frame, tab.Name) end)
    end
  end
  Local.select(frame, DEFAULT_PAGE)
  Local.buildTrack(frame.Pages.Rewards.Track)
  for _, kind in BattlePassConfig.KINDS do
    Local.buildQuests(frame.Pages.Quests[kind].List, kind)
  end
  task.spawn(Local.bindBuy, frame.Pages.Rewards.Premium.Buy)
  frame:GetPropertyChangedSignal("Visible"):Connect(function()
    if frame.Visible then Local.onOpened() end
  end)

  hudButton, toast, modal = button, toastFrame, frame
  toastPosition = toast.Position
  BattlePassEvent:FireServer("Sync")
  Local.render()
  Local.runToasts()
end

function Local.select(frame: any, name: string)
  for _, page in frame.Pages:GetChildren() do
    page.Visible = page.Name == name
  end
  for _, tab in frame.Nav:GetChildren() do
    if tab:IsA("GuiButton") then
      local selected = tab.Name == name
      tab.BackgroundColor3 = if selected then COLOR_SELECTED else COLOR_OFF
      ;(tab :: any).UIStroke.Color = if selected then WHITE else COLOR_LINE
    end
  end
end

-- Atualiza enquanto o modal estiver aberto e leva a trilha até o nível atual
function Local.onOpened()
  Local.scrollToLevel()
  if syncing then return end -- reaberto antes de o loop anterior parar: ele continua
  syncing = true
  while modal.Visible do
    BattlePassEvent:FireServer("Sync")
    task.wait(SYNC_INTERVAL)
  end
  syncing = false
end

function Local.scrollToLevel()
  if not state then return end
  local track = modal.Pages.Rewards.Track
  local level = BattlePassConfig.GetLevel(state.XP)
  local step = track.Template.Size.X.Offset + track.UIListLayout.Padding.Offset
  -- Em pixels da tela, com a escala deste momento: durante a animação de abrir, o Roblox reescala junto
  track.CanvasPosition = Vector2.new(math.max(0, level - 2) * step * modal.Fit.Scale, 0)
end

local function getIcon(reward: RewardsConfig.Reward): (string, Color3, string?)
  if reward.Drink then
    local drink = DrinksConfig.Drinks[reward.Drink]
    return drink.Icon, WHITE, drink.DisplayName
  end
  local slotName, rarityIndex = AccessoriesConfig.Parse(reward.Accessory)
  if slotName and rarityIndex then
    local slot, rarity = AccessoriesConfig.Slots[slotName], AccessoriesConfig.Rarities[rarityIndex]
    return slot.Icon, rarity.Color, `{rarity.Name} {slot.DisplayName}`
  end
  return CURRENCY_ICONS[reward.Currency or "Shoot"], WHITE, nil
end

function Local.buildTrack(track: any)
  for level, tracks in BattlePassConfig.Levels do
    local column = track.Template:Clone()
    column.Name = "Level" .. level
    column.LayoutOrder = level
    column.Node.Level.Text = tostring(level)
    column.Visible = true
    for _, name in BattlePassConfig.TRACKS do
      local card = column[name]
      card.Icon.Image, card.Icon.ImageColor3 = getIcon(tracks[name])
      card.Activated:Connect(function()
        if Local.canClaimReward(name, level) then BattlePassEvent:FireServer("ClaimReward", name, level) end
      end)
    end
    column.Parent = track
    columns[level] = column
  end
end

function Local.buildQuests(list: any, kind: BattlePassConfig.Kind)
  for index = 1, BattlePassConfig.QUESTS_PER_PERIOD do
    local row = list.Template:Clone()
    row.Name = "Quest" .. index
    row.LayoutOrder = index
    row.XP.Text = `+{BattlePassConfig.QUEST_XP[kind]} XP`
    row.Activated:Connect(function()
      local quest = state and state.Quests[kind].List[index]
      if quest and quest.Done and not quest.Claimed then
        BattlePassEvent:FireServer("ClaimQuest", kind, quest.Id)
      end
    end)
    row.Parent = list
    rows[kind][index] = row
  end
end

-- A compra é do controller Monetization (tag Monetization_Button). Aqui, só o texto do botão
function Local.bindBuy(button: any)
  local pass = MonetizationConfig.GamePasses[BattlePassConfig.PASS]
  local price: number? = nil
  local function refresh()
    button.Text = if button:GetAttribute("Unavailable") then "SOON"
      elseif price then `\u{E002} {price}`
      else "BUY"
  end
  button:GetAttributeChangedSignal("Unavailable"):Connect(refresh)
  refresh()
  if pass.Id == 0 then return end

  -- O preço vem do Roblox porque muda por região
  local ok, info = pcall(function()
    return MarketplaceService:GetProductInfoAsync(pass.Id, Enum.InfoType.GamePass)
  end)
  if ok then
    price = info.PriceInRobux
    refresh()
  end
end

function Local.canClaimReward(track: string, level: number): boolean
  if not state or level > BattlePassConfig.GetLevel(state.XP) then return false end
  if track == "Premium" and not state.Premium then return false end
  return not state.Claimed[track][tostring(level)]
end

local function formatReset(seconds: number): string
  local total = math.max(0, math.ceil(seconds))
  local days, hours, minutes = total // 86400, total // 3600 % 24, total // 60 % 60
  if days > 0 then return `{days}d {hours}h` end
  return string.format("%d:%02d:%02d", hours, minutes, total % 60)
end

local function formatGoal(quest: BattlePassConfig.Quest, value: number): string
  return FormatNumber(value // (quest.Unit or 1))
end

function Local.render()
  local current = state
  if not current or not modal then return end

  local rewardsReady = Local.renderTrack(current)
  local questsReady = false
  for _, kind in BattlePassConfig.KINDS do
    questsReady = Local.renderQuests(current, kind) or questsReady
  end

  modal.Nav.Rewards.Badge.Visible = rewardsReady
  modal.Nav.Quests.Badge.Visible = questsReady
  hudButton.Badge.Visible = rewardsReady or questsReady
end

function Local.renderTrack(current: BattlePassConfig.State): boolean
  local level, into, needed = BattlePassConfig.GetLevel(current.XP)
  local progress = modal.Progress
  progress.Level.Text = `Level {level}`
  progress.Bar.Fill.Size = UDim2.fromScale(if needed > 0 then into / needed else 1, 1)
  progress.Bar.XP.Text = if needed > 0 then `{into} / {needed} XP` else "MAX LEVEL"

  local premium = modal.Pages.Rewards.Premium
  premium.Lock.Visible = not current.Premium
  premium.Buy.Visible = not current.Premium
  premium.Owned.Visible = current.Premium

  local anyReady = false
  for index, column in columns do
    local reached = index <= level
    column.Node.BackgroundColor3 = if reached then COLOR_SELECTED else COLOR_OFF
    for _, track in BattlePassConfig.TRACKS do
      local card = column[track]
      local reward = BattlePassConfig.Levels[index][track]
      local amount = current.Amounts[track][index]
      local claimed = current.Claimed[track][tostring(index)] == true
      local ready = Local.canClaimReward(track, index)
      local _, _, name = getIcon(reward)
      anyReady = anyReady or ready

      card.Amount.Text = if reward.Accessory then name :: string
        elseif name then `{amount}x {name}`
        else `+{FormatNumber(amount)} {reward.Currency}`
      card.Lock.Visible = track == "Premium" and not current.Premium
      card.Dim.Visible = claimed or not reached or card.Lock.Visible
      card.Status.Text = if claimed then "CLAIMED" elseif ready then "CLAIM!" else "Level " .. index
      card.Status.BackgroundColor3 = if claimed then COLOR_CLAIMED elseif ready then COLOR_CLAIM else COLOR_OFF
      card.AutoButtonColor = ready
    end
  end
  return anyReady
end

function Local.renderQuests(current: BattlePassConfig.State, kind: BattlePassConfig.Kind): boolean
  local quests = current.Quests[kind]
  modal.Pages.Quests[kind].Reset.Text = "Resets in " .. formatReset(quests.ResetIn - (os.clock() - receivedAt))

  local anyReady = false
  for index, row in rows[kind] do
    local saved = quests.List[index]
    local quest = saved and BattlePassConfig.FindQuest(kind, saved.Id)
    row.Visible = quest ~= nil
    if not quest then continue end

    local ready = saved.Done and not saved.Claimed
    anyReady = anyReady or ready
    row.Title.Text = string.format(quest.Text, formatGoal(quest, saved.Goal))
    row.Bar.Fill.Size = UDim2.fromScale(saved.Progress / saved.Goal, 1)
    row.Bar.Value.Text = `{formatGoal(quest, saved.Progress)} / {formatGoal(quest, saved.Goal)}`
    row.Status.Visible = saved.Done
    row.XP.Visible = not saved.Done
    row.Status.Text = if saved.Claimed then "CLAIMED" else "CLAIM!"
    row.Status.BackgroundColor3 = if saved.Claimed then COLOR_CLAIMED else COLOR_CLAIM
    row.AutoButtonColor = ready
  end
  return anyReady
end

-- Um aviso por vez; os que chegam juntos esperam na fila
function Local.runToasts()
  if toastRunning or not toast then return end
  toastRunning = true
  task.spawn(function()
    while #toastQueue > 0 do
      local completed = table.remove(toastQueue, 1) :: BattlePassConfig.Completed
      local quest = BattlePassConfig.FindQuest(completed.Kind, completed.Id)
      if quest then Local.showToast(completed, quest) end
    end
    toastRunning = false
  end)
end

function Local.showToast(completed: BattlePassConfig.Completed, quest: BattlePassConfig.Quest)
  local hidden = UDim2.new(toastPosition.X, UDim.new(0, -toast.AbsoluteSize.Y - 20))
  toast.Title.Text = `{completed.Kind} Quest Complete!`
  toast.Detail.Text = string.format(quest.Text, formatGoal(quest, completed.Goal))
  toast.Position = hidden
  toast.Visible = true
  TweenService:Create(toast, TOAST_IN, { Position = toastPosition }):Play()
  Local.playSound()

  task.wait(TOAST_TIME)
  TweenService:Create(toast, TOAST_OUT, { Position = hidden }):Play()
  task.wait(TOAST_OUT.Time)
  toast.Visible = false
end

function Local.playSound()
  local sound = Instance.new("Sound")
  sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
  sound.PlaybackSpeed = 1.2
  -- Volume ajustável em Settings (o grupo "SFX" fica no SoundService do place)
  sound.SoundGroup = SoundService:FindFirstChild("SFX") :: SoundGroup?
  sound.Parent = SoundService
  sound:Play()
  Debris:AddItem(sound, 2)
end

return Public
