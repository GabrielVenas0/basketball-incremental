--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Services = ServerScriptService.Services
local DataStoreManager = require(Services.DataStoreManager)
local Layers = require(Services.Layers)
local Shoot = require(Services.Shoot)
local BossesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("BossesConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Cliente -> servidor: ("Sync") ou ("Start", chefe). Servidor -> cliente: BossesConfig.State
local BossesEvent = RemoteManager.GetEvent("BossesEvent")

local REQUEST_COOLDOWN = 0.2
local TICK = 0.5 -- intervalo entre dois envios do placar

type ActiveDuel = { boss: string, startedAt: number, score: number }

local nextRequestAt: { [Player]: number } = {}
local duels: { [Player]: ActiveDuel } = {}

local Local = {}
local Public = {}

function Public.Init()
  BossesEvent.OnServerEvent:Connect(Local.onRequest)
  DataStoreManager.OnLoaded(function(player)
    local data = DataStoreManager.GetData(player)
    if data then Local.send(player, data) end
  end)
  -- Só cestas contam: Shoot comprado ou de recompensa não entra no duelo
  Shoot.OnScored(function(player, amount)
    local duel = duels[player]
    if duel then duel.score += amount end
  end)
  Players.PlayerRemoving:Connect(function(player)
    nextRequestAt[player] = nil
    duels[player] = nil
  end)
end

function Local.onRequest(player: Player, action: any, argument: any)
  local now = os.clock()
  if now < (nextRequestAt[player] or 0) then return end
  nextRequestAt[player] = now + REQUEST_COOLDOWN

  -- Com o perfil ainda carregando, OnLoaded envia o estado
  local data = DataStoreManager.GetData(player)
  if not data then return end

  if action == "Start" and Local.canStart(player, data, argument) then
    -- Bolas lançadas antes do duelo não contam: paga já as que estão no ar
    Shoot.PayPending(player)
    local duel = { boss = argument, startedAt = os.clock(), score = 0 }
    duels[player] = duel
    task.spawn(Local.runDuel, player, duel)
    return
  end
  Local.send(player, data)
end

function Local.canStart(player: Player, data: any, bossName: any): boolean
  local boss = if type(bossName) == "string" then BossesConfig.Bosses[bossName] else nil
  if not boss or duels[player] or data.Bosses.Defeated[bossName] then return false end
  return Layers.IsUnlocked(player, boss.UnlocksLayer - 1) and Local.isNearArena(player, bossName)
end

-- Sem arena no mapa, o chefe não pode ser desafiado
function Local.isNearArena(player: Player, bossName: string): boolean
  local character = player.Character
  local root = character and character:FindFirstChild("HumanoidRootPart")
  if not root or not root:IsA("BasePart") then return false end
  for _, arena in CollectionService:GetTagged(BossesConfig.ARENA_TAG) do
    if arena:IsA("Model") and arena:IsDescendantOf(Workspace) and arena:GetAttribute("Boss") == bossName
      and (arena:GetPivot().Position - root.Position).Magnitude <= BossesConfig.ARENA_RANGE then
      return true
    end
  end
  return false
end

function Local.runDuel(player: Player, duel: ActiveDuel)
  local boss = BossesConfig.Bosses[duel.boss]
  local duration = boss.Duration
  -- Acaba no fim do tempo ou assim que o jogador passa do total do chefe
  while os.clock() - duel.startedAt < duration and duel.score <= boss.Score do
    local data = DataStoreManager.GetData(player)
    if duels[player] ~= duel or not data then return end
    Local.send(player, data)
    task.wait(math.min(TICK, math.max(duration - (os.clock() - duel.startedAt), 0)))
  end
  if duels[player] == duel then Local.finish(player, duel) end
end

function Local.finish(player: Player, duel: ActiveDuel)
  -- As bolas que já estavam no ar no fim do tempo contam
  Shoot.PayPending(player)
  local data = DataStoreManager.GetData(player)
  if data then
    local boss = BossesConfig.Bosses[duel.boss]
    local won = duel.score > boss.Score
    if won then
      data.Bosses.Defeated[duel.boss] = true
      Layers.Unlock(player, boss.UnlocksLayer)
    end
    Local.send(player, data, if won then "Win" else "Lose")
  end
  duels[player] = nil
end

function Local.send(player: Player, data: any, result: string?)
  local duel = duels[player]
  local duelState = nil
  if duel then
    local boss = BossesConfig.Bosses[duel.boss]
    local progress = math.min((os.clock() - duel.startedAt) / boss.Duration, 1)
    duelState = {
      Boss = duel.boss,
      TimeLeft = boss.Duration * (1 - progress),
      PlayerScore = duel.score,
      BossScore = math.floor(boss.Score * progress),
    }
  end
  BossesEvent:FireClient(player, { Defeated = data.Bosses.Defeated, Duel = duelState, Result = result })
end

return Public
