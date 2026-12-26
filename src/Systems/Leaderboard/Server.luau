--!strict
-- Conta o tempo de jogo, grava os totais dos jogadores em OrderedDataStores e distribui os rankings
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserService = game:GetService("UserService")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataStoreManager = require(ServerScriptService.Services.DataStoreManager)
local LeaderboardConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("LeaderboardConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Bidirecional: o cliente pede os rankings ao entrar; o servidor reenvia a todos quando atualizam
local LeaderboardEvent = RemoteManager.GetEvent("LeaderboardEvent")

local PLAYTIME_INTERVAL = 10
local REFRESH_INTERVAL = 60
local REFRESHES_PER_SAVE = 2 -- grava os totais a cada 2 atualizações
local REQUEST_COOLDOWN = 1
local MAX_VALUE = 2 ^ 53 -- acima disso um número do Luau deixa de representar inteiros exatos
local CLOSE_TIMEOUT = 20

-- Os testes no Studio não entram no ranking de verdade
local STORE_PREFIX = if RunService:IsStudio() then "development_" else ""

local stores: { [string]: OrderedDataStore } = {}
local rankings: { [string]: { LeaderboardConfig.Entry } } = {}
local names: { [number]: string } = {}
local countedAt: { [Player]: number } = {}
local nextRequestAt: { [Player]: number } = {}
-- Último valor gravado de cada jogador, por campo: evita gravar o que não mudou
local savedValues: { [Player]: { [string]: number } } = {}
local pendingSaves = 0

local Local = {}
local Public = {}

function Public.Init()
  LeaderboardEvent.OnServerEvent:Connect(Local.onRequest)
  Players.PlayerRemoving:Connect(function(player)
    nextRequestAt[player] = nil
  end)
  DataStoreManager.OnBeforeRelease(Local.onRelease)
  game:BindToClose(Local.onClose)
end

function Public.Start()
  task.spawn(function()
    while true do
      for _, player in Players:GetPlayers() do
        Public.CountPlayTime(player)
      end
      task.wait(PLAYTIME_INTERVAL)
    end
  end)

  -- Sem acesso ao DataStore (place não publicado, ou API desligada no Studio) não há ranking
  local ok, err = pcall(function()
    for _, board in LeaderboardConfig.Boards do
      stores[board.Key] = DataStoreService:GetOrderedDataStore(STORE_PREFIX .. board.Store)
    end
  end)
  if not ok then
    warn("Leaderboard: DataStore indisponível: " .. tostring(err))
    return
  end

  local round = 0
  while true do
    if round > 0 and round % REFRESHES_PER_SAVE == 0 then
      for _, player in Players:GetPlayers() do
        local data = DataStoreManager.GetData(player)
        if data then Local.savePlayer(player, data) end
      end
    end
    Local.refresh()
    round += 1
    task.wait(REFRESH_INTERVAL)
  end
end

-- Soma o tempo desde a última contagem. Pode ser chamado a qualquer momento
function Public.CountPlayTime(player: Player)
  if not DataStoreManager.GetData(player) then return end

  local now = os.clock()
  DataStoreManager.AddLifetime(player, "PlayTime", now - (countedAt[player] or now))
  countedAt[player] = now
end

-- Última chance de contar o tempo antes de o perfil ser salvo; não pode usar yield
function Local.onRelease(player: Player)
  Public.CountPlayTime(player)
  countedAt[player] = nil

  local data = DataStoreManager.GetData(player)
  if not data then return end
  pendingSaves += 1
  -- Adiado para rodar depois dos outros callbacks, que ainda pagam as bolas no ar
  task.defer(function()
    local ok, err = pcall(Local.savePlayer, player, data)
    if not ok then warn("Leaderboard: " .. tostring(err)) end
    savedValues[player] = nil
    pendingSaves -= 1
  end)
end

-- O servidor só pode fechar depois das gravações de quem estava jogando
function Local.onClose()
  local start = os.clock()
  -- Os perfis são liberados durante o fechamento: espera eles chegarem aqui
  while os.clock() - start < CLOSE_TIMEOUT and (pendingSaves > 0 or next(countedAt) ~= nil) do
    task.wait(0.1)
  end
end

function Local.savePlayer(player: Player, data: any)
  if player.UserId <= 0 then return end -- jogadores de teste do Studio

  local saved = savedValues[player] or {}
  savedValues[player] = saved
  for _, board in LeaderboardConfig.Boards do
    local store = stores[board.Key]
    local value = math.floor(math.min(data.Lifetime[board.Field], MAX_VALUE))
    if store and value > 0 and value ~= saved[board.Field] then
      local ok, err = pcall(function()
        store:SetAsync(tostring(player.UserId), value)
      end)
      if ok then
        saved[board.Field] = value
      else
        warn(`Leaderboard: não gravou {board.Key} de {player.Name}: {tostring(err)}`)
      end
    end
  end
end

-- Relê os rankings. Se uma leitura falhar, mantém o anterior
function Local.refresh()
  for _, board in LeaderboardConfig.Boards do
    local ok, result = pcall(function()
      return stores[board.Key]:GetSortedAsync(false, LeaderboardConfig.MAX_ENTRIES):GetCurrentPage()
    end)
    if ok then
      rankings[board.Key] = Local.toEntries(result)
    else
      warn(`Leaderboard: não leu {board.Key}: {tostring(result)}`)
    end
  end
  LeaderboardEvent:FireAllClients(rankings)
end

function Local.toEntries(page: { { key: string, value: any } }): { LeaderboardConfig.Entry }
  local missing = {}
  for _, item in page do
    local userId = tonumber(item.key)
    if userId and not names[userId] then table.insert(missing, userId) end
  end
  if #missing > 0 then
    local ok, infos = pcall(function()
      return UserService:GetUserInfosByUserIdsAsync(missing)
    end)
    if ok then
      for _, info in infos do
        names[info.Id] = info.DisplayName
      end
    end
  end

  local entries = {}
  for _, item in page do
    local userId = tonumber(item.key)
    if userId then
      table.insert(entries, { UserId = userId, Name = names[userId] or "Player", Value = item.value })
    end
  end
  return entries
end

function Local.onRequest(player: Player)
  local now = os.clock()
  if now < (nextRequestAt[player] or 0) then return end
  nextRequestAt[player] = now + REQUEST_COOLDOWN
  LeaderboardEvent:FireClient(player, rankings)
end

return Public
