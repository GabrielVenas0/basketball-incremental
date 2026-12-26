--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Services = ServerScriptService.Services
local Currency = require(Services.Currency)
local DataStoreManager = require(Services.DataStoreManager)
local Leaderboard = require(Services.Leaderboard)
local Shoot = require(Services.Shoot)
local Upgrade = require(Services.Upgrade)
local RebirthConfig = require(ReplicatedStorage:WaitForChild("RebirthConfig"))
local RewardsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RewardsConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Cliente -> servidor: ("Sync"), ("Playtime", índice) ou ("Daily"). Servidor -> cliente: RewardsConfig.State
local RewardsEvent = RemoteManager.GetEvent("RewardsEvent")

local REQUEST_COOLDOWN = 0.2
local INCOME_INTERVAL = 10

local nextRequestAt: { [Player]: number } = {}
local waitingData: { [Player]: boolean } = {}

local Local = {}
local Public = {}

function Public.Init()
  RewardsEvent.OnServerEvent:Connect(Local.onRequest)
  Players.PlayerRemoving:Connect(function(player)
    nextRequestAt[player] = nil
  end)
end

function Public.Start()
  while true do
    for _, player in Players:GetPlayers() do
      local data = DataStoreManager.GetData(player)
      if data then Local.updateBestIncome(player, data) end
    end
    task.wait(INCOME_INTERVAL)
  end
end

-- O cliente só diz o que quer resgatar; tempo, dia e valor são sempre calculados aqui
function Local.onRequest(player: Player, action: any, index: any)
  local now = os.clock()
  if now < (nextRequestAt[player] or 0) then return end
  nextRequestAt[player] = now + REQUEST_COOLDOWN

  local data: any = DataStoreManager.GetData(player)
  if not data then
    -- Ao entrar, o perfil pode ainda estar carregando
    if waitingData[player] then return end
    waitingData[player] = true
    while not data and player.Parent do
      task.wait(0.2)
      data = DataStoreManager.GetData(player)
    end
    waitingData[player] = nil
    if not data then return end
    action = "Sync"
  end

  Leaderboard.CountPlayTime(player)
  Local.updateBestIncome(player, data)
  local today = os.time() // RewardsConfig.DAY
  Local.rollPlaytime(data, today)

  if action == "Playtime" then
    Local.claimPlaytime(player, data, index)
  elseif action == "Daily" then
    Local.claimDaily(player, data, today)
  end
  RewardsEvent:FireClient(player, Local.getState(player, data, today))
end

-- Cada dia começa do zero: guarda o PlayTime total do começo do dia
function Local.rollPlaytime(data: any, today: number)
  local playtime = data.Rewards.Playtime
  if playtime.Day == today then return end
  playtime.Day = today
  playtime.StartedAt = data.Lifetime.PlayTime
  playtime.Claimed = {}
end

function Local.getPlayedSeconds(data: any): number
  return data.Lifetime.PlayTime - data.Rewards.Playtime.StartedAt
end

-- Dia da sequência a resgatar e se já pode
function Local.getDaily(data: any, today: number): (number, boolean)
  local daily = data.Rewards.Daily
  if daily.LastDay == today then return daily.Streak + 1, false end
  if daily.LastDay == today - 1 and daily.Streak < #RewardsConfig.Daily then
    return daily.Streak + 1, true
  end
  return 1, true
end

function Local.claimPlaytime(player: Player, data: any, index: any)
  if type(index) ~= "number" then return end
  local reward = RewardsConfig.Playtime[index]
  if not reward then return end

  local claimed = data.Rewards.Playtime.Claimed
  local key = tostring(index)
  if claimed[key] or Local.getPlayedSeconds(data) < (reward.Minutes or 0) * 60 then return end

  -- Marca e paga sem yield no meio
  claimed[key] = true
  Currency.Add(player, reward.Currency, Local.getAmount(data, reward))
end

function Local.claimDaily(player: Player, data: any, today: number)
  local day, canClaim = Local.getDaily(data, today)
  if not canClaim then return end

  local daily = data.Rewards.Daily
  daily.Streak = day
  daily.LastDay = today
  local reward = RewardsConfig.Daily[day]
  Currency.Add(player, reward.Currency, Local.getAmount(data, reward))
end

-- O maior ganho já alcançado: o valor não cai logo depois de um Rebirth
function Local.updateBestIncome(player: Player, data: any)
  data.Rewards.BestIncome = math.max(data.Rewards.BestIncome, Shoot.GetIncome(player, data))
end

function Local.getAmount(data: any, reward: RewardsConfig.Reward): number
  local shoot = math.floor(data.Rewards.BestIncome * reward.IncomeSeconds)
  if reward.Currency == "Rebirths" then
    shoot = RebirthConfig.GetGain(shoot, Upgrade.GetValue(data, "RebirthMultiplier"))
  end
  return math.max(shoot, reward.Min)
end

function Local.getState(player: Player, data: any, today: number): RewardsConfig.State
  local function amounts(rewards: { RewardsConfig.Reward }): { number }
    local list = {}
    for index, reward in rewards do
      list[index] = Local.getAmount(data, reward)
    end
    return list
  end

  local nextDay, canClaim = Local.getDaily(data, today)
  return {
    Playtime = {
      Seconds = Local.getPlayedSeconds(data),
      Claimed = data.Rewards.Playtime.Claimed,
      Amounts = amounts(RewardsConfig.Playtime),
    },
    Daily = { Next = nextDay, CanClaim = canClaim, Amounts = amounts(RewardsConfig.Daily) },
    ResetIn = (today + 1) * RewardsConfig.DAY - os.time(),
  }
end

return Public
