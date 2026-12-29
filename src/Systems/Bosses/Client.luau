--!strict
-- Arena e placar do duelo, feitos no Studio:
--   Model com a tag Boss_Arena: Prompt com Sign.<Title|Status> e ProximityPrompt
--   MainHUD.BossDuel: Timer, PlayerScore, BossScore e BossName (escondido fora do duelo)
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BossesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("BossesConfig"))
local FormatNumber = require(ReplicatedStorage:WaitForChild("FormatNumber"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local BossesEvent = RemoteManager.GetEvent("BossesEvent")
local player = Players.LocalPlayer

local PIECES_TIMEOUT = 15
local RESULT_TIME = 4 -- segundos que o resultado fica na tela

local state: BossesConfig.State? = nil
local resultId = 0 -- para o resultado antigo não esconder um duelo novo
local board: any = nil

local Local = {}
local Public = {}

function Public.Init()
  BossesEvent.OnClientEvent:Connect(Local.onState)
  CollectionService:GetInstanceAddedSignal(BossesConfig.ARENA_TAG):Connect(function(arena)
    task.spawn(Local.renderArena, arena)
  end)
  ProximityPromptService.PromptTriggered:Connect(function(prompt)
    local arena = prompt:FindFirstAncestorWhichIsA("Model")
    if arena and arena:HasTag(BossesConfig.ARENA_TAG) then
      BossesEvent:FireServer("Start", arena:GetAttribute("Boss"))
    end
  end)
end

function Public.Start()
  BossesEvent:FireServer("Sync")
  Local.renderArenas()
  board = player:WaitForChild("PlayerGui"):WaitForChild("MainHUD"):WaitForChild("BossDuel", PIECES_TIMEOUT)
  if not board then warn("Bosses: falta BossDuel no MainHUD") end
end

function Local.onState(received: BossesConfig.State)
  state = received
  Local.renderArenas()
  Local.renderBoard(received)
end

function Local.renderBoard(current: BossesConfig.State)
  if not board or not current.Duel then return end
  resultId += 1
  local duel = current.Duel
  board.PlayerScore.Text = FormatNumber(duel.PlayerScore)
  board.BossScore.Text = FormatNumber(duel.BossScore)
  board.Timer.Text = if current.Result == "Win" then "WIN!"
    elseif current.Result == "Lose" then "LOST"
    else tostring(math.ceil(duel.TimeLeft))
  board.Visible = true

  if current.Result then
    local id = resultId
    task.delay(RESULT_TIME, function()
      if resultId == id then board.Visible = false end
    end)
  end
end

function Local.renderArenas()
  for _, arena in CollectionService:GetTagged(BossesConfig.ARENA_TAG) do
    task.spawn(Local.renderArena, arena)
  end
end

function Local.renderArena(arena: any)
  if not arena:IsDescendantOf(Workspace) then return end
  local bossName = arena:GetAttribute("Boss")
  local boss = BossesConfig.Bosses[bossName]
  local piece = arena:WaitForChild("Prompt", PIECES_TIMEOUT)
  local prompt = piece and piece:WaitForChild("ProximityPrompt", PIECES_TIMEOUT)
  local sign = piece and piece:WaitForChild("Sign", PIECES_TIMEOUT)
  local title = sign and sign:WaitForChild("Title", PIECES_TIMEOUT)
  local status = sign and sign:WaitForChild("Status", PIECES_TIMEOUT)
  if not (boss and prompt and title and status) then
    warn(`Bosses: {arena:GetFullName()} sem Prompt completo ou um chefe válido no atributo "Boss"`)
    return
  end

  local defeated = state ~= nil and state.Defeated[bossName] == true
  local dueling = state ~= nil and state.Duel ~= nil and state.Result == nil
  title.Text = boss.DisplayName
  status.Text = if defeated then "DEFEATED"
    else `Beat {FormatNumber(boss.Score)} Shoot in {boss.Duration}s!`
  prompt.ObjectText = boss.DisplayName
  prompt.ActionText = "Challenge"
  prompt.Enabled = state ~= nil and not defeated and not dueling
end

return Public
