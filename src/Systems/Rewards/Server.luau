--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Services = ServerScriptService.Services
local Accessories = require(Services.Accessories)
local Currency = require(Services.Currency)
local DataStoreManager = require(Services.DataStoreManager)
local Drinks = require(Services.Drinks)
local Shoot = require(Services.Shoot)
local Upgrade = require(Services.Upgrade)
local RebirthConfig = require(ReplicatedStorage:WaitForChild("RebirthConfig"))
local RewardsConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RewardsConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Cliente -> servidor: ("Sync"), ("Playtime", índice) ou ("Daily"). Servidor -> cliente: RewardsConfig.State
local RewardsEvent = RemoteManager.GetEvent("RewardsEvent")

local REQUEST_COOLDOWN = 0.2
local INCOME_INTERVAL = 10

local joinedAt: { [Player]: number } = {}
local nextRequestAt: { [Player]: number } = {}
local waitingData: { [Player]: boolean } = {}

local Local = {}
local Public = {}

function Public.Init()
  RewardsEvent.OnServerEvent:Connect(Local.onRequest)
  Players.PlayerAdded:Connect(Local.onPlayerAdded)
  Players.PlayerRemoving:Connect(function(player)
    joinedAt[player] = nil
    nextRequestAt[player] = nil
  end)
end

function Public.Start()
  for _, player in Players:GetPlayers() do
    Local.onPlayerAdded(player)
  end
  while true do
    DataStoreManager.ForEachLoaded("Rewards", Local.updateBestIncome)
    task.wait(INCOME_INTERVAL)
  end
end

function Local.onPlayerAdded(player: Player)
  joinedAt[player] = joinedAt[player] or os.clock()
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

-- Um novo dia libera todos os prêmios de novo
function Local.rollPlaytime(data: any, today: number)
  local playtime = data.Rewards.Playtime
  if playtime.Day == today then return end
  playtime.Day = today
  playtime.Claimed = {}
end

-- Tempo da sessão atual, contado no máximo desde as 00:00 UTC
function Local.getPlayedSeconds(player: Player): number
  local now = os.clock()
  return math.min(now - (joinedAt[player] or now), os.time() % RewardsConfig.DAY)
end

-- Dia a resgatar e se já pode. O progresso nunca volta por ausência: só recomeça depois do último dia
function Local.getDaily(data: any, today: number): (number, boolean)
  local daily = data.Rewards.Daily
  if daily.LastDay == today then return daily.Streak + 1, false end
  if daily.Streak >= #RewardsConfig.Daily then return 1, true end
  return daily.Streak + 1, true
end

function Local.claimPlaytime(player: Player, data: any, index: any)
  if type(index) ~= "number" then return end
  local reward = RewardsConfig.Playtime[index]
  if not reward then return end

  local claimed = data.Rewards.Playtime.Claimed
  local key = tostring(index)
  if claimed[key] or Local.getPlayedSeconds(player) < (reward.Minutes or 0) * 60 then return end

  -- Marca e paga sem yield no meio
  claimed[key] = true
  Public.Pay(player, data, reward)
end

function Local.claimDaily(player: Player, data: any, today: number)
  local day, canClaim = Local.getDaily(data, today)
  if not canClaim then return end

  local daily = data.Rewards.Daily
  daily.Streak = day
  daily.LastDay = today
  local reward = RewardsConfig.Daily[day]
  Public.Pay(player, data, reward)
end

-- O maior ganho já alcançado: o valor não cai logo depois de um Rebirth
function Local.updateBestIncome(player: Player, data: any)
  data.Rewards.BestIncome = math.max(data.Rewards.BestIncome, Shoot.GetIncome(player, data))
end

-- Também usado pelo passe de batalha
function Public.Pay(player: Player, data: any, reward: RewardsConfig.Reward)
  local amount = Public.GetAmount(data, reward)
  if reward.Drink then
    Drinks.Give(player, reward.Drink, amount)
  elseif reward.Accessory then
    Accessories.Give(player, reward.Accessory, amount)
  elseif reward.Currency then
    Currency.Add(player, reward.Currency, amount)
  end
end

function Public.GetAmount(data: any, reward: RewardsConfig.Reward): number
  if reward.Drink or reward.Accessory then return reward.Count or 1 end

  local shoot = math.floor(data.Rewards.BestIncome * (reward.IncomeSeconds or 0))
  if reward.Currency == "Rebirths" then
    shoot = RebirthConfig.GetGain(shoot, Upgrade.GetValue(data, "RebirthMultiplier"))
  end
  return math.max(shoot, reward.Min or 0)
end

function Local.getState(player: Player, data: any, today: number): RewardsConfig.State
  local function amounts(rewards: { RewardsConfig.Reward }): { number }
    local list = {}
    for index, reward in rewards do
      list[index] = Public.GetAmount(data, reward)
    end
    return list
  end

  local nextDay, canClaim = Local.getDaily(data, today)
  return {
    Playtime = {
      Seconds = Local.getPlayedSeconds(player),
      Claimed = data.Rewards.Playtime.Claimed,
      Amounts = amounts(RewardsConfig.Playtime),
    },
    Daily = { Next = nextDay, CanClaim = canClaim, Amounts = amounts(RewardsConfig.Daily) },
    ResetIn = (today + 1) * RewardsConfig.DAY - os.time(),
  }
end

return Public
