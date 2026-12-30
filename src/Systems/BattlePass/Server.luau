--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Services = ServerScriptService.Services
local DataStoreManager = require(Services.DataStoreManager)
local Monetization = require(Services.Monetization)
local Rewards = require(Services.Rewards)
local AccessoriesConfig = require(ReplicatedStorage:WaitForChild("AccessoriesConfig"))
local BattlePassConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("BattlePassConfig"))
local DrinksConfig = require(ReplicatedStorage:WaitForChild("DrinksConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Cliente -> servidor: ("Sync"), ("ClaimQuest", "Daily" | "Weekly", id) ou
--   ("ClaimReward", "Free" | "Premium", nível).
-- Servidor -> cliente: (BattlePassConfig.State, { BattlePassConfig.Completed }?)
local BattlePassEvent = RemoteManager.GetEvent("BattlePassEvent")

local REQUEST_COOLDOWN = 0.15 -- vale em separado para o Sync e para os resgates
local TICK = 1 -- intervalo para notar quests concluídas e a virada do dia

local nextRequestAt: { [Player]: number } = {}
local nextSyncAt: { [Player]: number } = {}

local Local = {}
local Public = {}

function Public.Init()
  Local.validateConfig()
  BattlePassEvent.OnServerEvent:Connect(Local.onRequest)
  DataStoreManager.OnLoaded(function(player)
    local data = DataStoreManager.GetData(player)
    if not data then return end
    Local.rollQuests(data)
    Local.send(player, data)
  end)
  -- Compra do passe premium
  Monetization.OnStateChanged(function(player)
    local data = DataStoreManager.GetData(player)
    if data then Local.send(player, data) end
  end)
  Players.PlayerRemoving:Connect(function(player)
    nextRequestAt[player] = nil
    nextSyncAt[player] = nil
  end)
end

function Public.Start()
  while true do
    task.wait(TICK)
    DataStoreManager.ForEachLoaded("BattlePass", Local.tick)
  end
end

-- Erro de configuração falha alto, no início
function Local.validateConfig()
  for level, tracks in BattlePassConfig.Levels do
    for _, track in BattlePassConfig.TRACKS do
      local reward = tracks[track]
      local drink = reward.Drink and DrinksConfig.Drinks[reward.Drink]
      local slotName = AccessoriesConfig.Parse(reward.Accessory)
      if not (reward.Currency or drink or slotName) then
        error(`BattlePass: recompensa {track} inválida no nível {level}`)
      end
      -- Sorte paga é item aleatório pago (ver Monetization.IsPaidRandomRestricted)
      if track == "Premium" and ((drink and drink.Buff == "Luck")
        or (slotName and AccessoriesConfig.Slots[slotName].Stat == "Luck")) then
        error(`BattlePass: a recompensa Premium do nível {level} não pode dar sorte`)
      end
    end
  end
end

function Local.getStat(data: any, stat: string): number
  return if stat == "ShotCount" then data.ShotCount else data.Lifetime[stat]
end

-- Troca as quests que venceram e credita o XP das concluídas que não foram resgatadas.
-- O progresso é o quanto a estatística cresceu desde aqui (Start)
function Local.rollQuests(data: any): boolean
  local rolled = false
  for _, kind in BattlePassConfig.KINDS do
    local state = data.BattlePass[kind]
    local period = BattlePassConfig.GetPeriod(kind, os.time())
    if state.Period == period then continue end

    rolled = true
    for _, saved in state.Quests do
      if not saved.Claimed and Local.getProgress(data, kind, saved) >= saved.Goal then
        Local.addQuestXP(data, kind)
      end
    end
    state.Period = period
    state.Quests = {}
    for _, quest in BattlePassConfig.PickQuests(kind, period) do
      local scaled = math.floor(data.Rewards.BestIncome * (quest.IncomeSeconds or 0))
      table.insert(state.Quests, {
        Id = quest.Id,
        Goal = quest.Goal or math.max(scaled, quest.Min or 1),
        Start = Local.getStat(data, quest.Stat),
        Done = false,
        Claimed = false,
      })
    end
  end
  return rolled
end

function Local.tick(player: Player, data: any)
  local rolled = Local.rollQuests(data)
  local completed = Local.checkCompleted(data)
  if rolled or #completed > 0 then
    Local.send(player, data, completed)
  end
end

-- Done fica salvo: cada quest avisa uma vez só
function Local.checkCompleted(data: any): { BattlePassConfig.Completed }
  local completed: { BattlePassConfig.Completed } = {}
  for _, kind in BattlePassConfig.KINDS do
    for _, saved in data.BattlePass[kind].Quests do
      if not saved.Done and Local.getProgress(data, kind, saved) >= saved.Goal then
        saved.Done = true
        table.insert(completed, { Kind = kind, Id = saved.Id, Goal = saved.Goal })
      end
    end
  end
  return completed
end

function Local.getProgress(data: any, kind: BattlePassConfig.Kind, saved: any): number
  if saved.Done then return saved.Goal end
  local quest = BattlePassConfig.FindQuest(kind, saved.Id)
  if not quest then return 0 end
  return math.clamp(Local.getStat(data, quest.Stat) - saved.Start, 0, saved.Goal)
end

-- O cliente só diz o que quer resgatar; progresso, nível, posse do passe e valor são calculados aqui
function Local.onRequest(player: Player, action: any, group: any, target: any)
  -- O modal aberto envia Sync sozinho: com um limite só, ele faria o servidor ignorar um resgate
  local nextAt = if action == "Sync" then nextSyncAt else nextRequestAt
  local now = os.clock()
  if now < (nextAt[player] or 0) then return end
  nextAt[player] = now + REQUEST_COOLDOWN

  -- Com o perfil ainda carregando, OnLoaded envia o estado
  local data = DataStoreManager.GetData(player)
  if not data then return end

  -- Antes do resgate: a virada já paga as quests vencidas, que não podem ser pagas de novo
  Local.rollQuests(data)
  local completed = Local.checkCompleted(data)
  if action == "ClaimQuest" then
    Local.claimQuest(data, group, target)
  elseif action == "ClaimReward" then
    Local.claimReward(player, data, group, target)
  end
  Local.send(player, data, completed)
end

function Local.addQuestXP(data: any, kind: BattlePassConfig.Kind)
  local pass = data.BattlePass
  pass.XP = math.min(pass.XP + BattlePassConfig.QUEST_XP[kind], BattlePassConfig.MAX_XP)
end

function Local.claimQuest(data: any, kind: any, id: any)
  if not table.find(BattlePassConfig.KINDS, kind) then return end
  for _, saved in data.BattlePass[kind].Quests do
    if saved.Id == id and saved.Done and not saved.Claimed then
      saved.Claimed = true
      Local.addQuestXP(data, kind)
      return
    end
  end
end

function Local.claimReward(player: Player, data: any, track: any, level: any)
  if not table.find(BattlePassConfig.TRACKS, track) or type(level) ~= "number" then return end
  local tracks = BattlePassConfig.Levels[level] -- nil para NaN, frações e níveis que não existem
  if not tracks or level > BattlePassConfig.GetLevel(data.BattlePass.XP) then return end
  if track == "Premium" and not Monetization.Owns(player, BattlePassConfig.PASS) then return end

  -- Marca e paga sem yield no meio
  local claimed = data.BattlePass.Claimed[track]
  local key = tostring(level)
  if claimed[key] then return end
  claimed[key] = true
  Rewards.Pay(player, data, tracks[track])
end

function Local.send(player: Player, data: any, completed: { BattlePassConfig.Completed }?)
  local pass = data.BattlePass
  local amounts: { [string]: { number } } = {}
  for _, track in BattlePassConfig.TRACKS do
    local list = {}
    for level, tracks in BattlePassConfig.Levels do
      list[level] = Rewards.GetAmount(data, tracks[track])
    end
    amounts[track] = list
  end

  local quests: any = {}
  for _, kind in BattlePassConfig.KINDS do
    local list: { BattlePassConfig.QuestState } = {}
    for _, saved in pass[kind].Quests do
      if BattlePassConfig.FindQuest(kind, saved.Id) then
        table.insert(list, {
          Id = saved.Id,
          Goal = saved.Goal,
          Progress = Local.getProgress(data, kind, saved),
          Done = saved.Done,
          Claimed = saved.Claimed,
        })
      end
    end
    local _, endsAt = BattlePassConfig.GetPeriod(kind, os.time())
    quests[kind] = { ResetIn = endsAt - os.time(), List = list }
  end

  local state: BattlePassConfig.State = {
    XP = pass.XP,
    Premium = Monetization.Owns(player, BattlePassConfig.PASS),
    Claimed = pass.Claimed,
    Amounts = amounts,
    Quests = quests,
  }
  BattlePassEvent:FireClient(player, state, completed)
end

return Public
