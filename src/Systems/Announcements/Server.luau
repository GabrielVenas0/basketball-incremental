--!strict
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnnouncementsConfig = require(ReplicatedStorage:WaitForChild("AnnouncementsConfig"))
local ShotConfig = require(ReplicatedStorage:WaitForChild("ShotConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Servidor -> cliente: (nome do jogador, efeito, veio de outro servidor?). O cliente não envia nada
local AnnouncementsEvent = RemoteManager.GetEvent("AnnouncementsEvent")

local SUBSCRIBE_ATTEMPTS = 5
local SUBSCRIBE_DELAY = 10
local MAX_NAME_LENGTH = 200 -- bytes

local nextAt: { [Player]: number } = {}
local waiting: { [Player]: ShotConfig.Effect } = {} -- o mais raro que saiu durante o intervalo

local Local = {}
local Public = {}

function Public.Init()
  Players.PlayerRemoving:Connect(function(player)
    nextAt[player] = nil
    waiting[player] = nil
  end)
end

function Public.Start()
  for attempt = 1, SUBSCRIBE_ATTEMPTS do
    local success, err = pcall(function()
      MessagingService:SubscribeAsync(AnnouncementsConfig.TOPIC, Local.onMessage)
    end)
    if success then return end
    warn(`Announcements: sem avisos de outros servidores (tentativa {attempt}): {tostring(err)}`)
    task.wait(SUBSCRIBE_DELAY * attempt)
  end
end

-- Anuncia o efeito, se for raro o bastante e respeitando o intervalo do jogador
function Public.Announce(player: Player, effectName: string)
  local effect = ShotConfig.FindEffect(effectName)
  if not effect or player.Parent ~= Players then return end
  if effect.chance > math.max(AnnouncementsConfig.SERVER_CHANCE, AnnouncementsConfig.GLOBAL_CHANCE) then return end

  local wait = (nextAt[player] or 0) - os.clock()
  if wait <= 0 and not waiting[player] then
    Local.send(player, effect)
    return
  end

  local current = waiting[player]
  if not current or effect.chance < current.chance then waiting[player] = effect end
  if current then return end -- o envio já está agendado
  task.delay(wait, function()
    local rarest = waiting[player]
    waiting[player] = nil
    if rarest and player.Parent == Players then Local.send(player, rarest) end
  end)
end

function Local.send(player: Player, effect: ShotConfig.Effect)
  nextAt[player] = os.clock() + AnnouncementsConfig.PLAYER_INTERVAL
  if effect.chance <= AnnouncementsConfig.SERVER_CHANCE then
    AnnouncementsEvent:FireAllClients(player.DisplayName, effect.name, false)
  end
  if effect.chance <= AnnouncementsConfig.GLOBAL_CHANCE then
    task.spawn(Local.publish, { Name = player.DisplayName, Effect = effect.name, JobId = game.JobId })
  end
end

function Local.publish(message: { [string]: string })
  local success, err = pcall(function()
    MessagingService:PublishAsync(AnnouncementsConfig.TOPIC, message)
  end)
  if not success then warn("Announcements: aviso global não enviado: " .. tostring(err)) end
end

function Local.onMessage(message: any)
  local data = message.Data
  if type(data) ~= "table" or type(data.Name) ~= "string" or #data.Name > MAX_NAME_LENGTH then return end
  if type(data.Effect) ~= "string" or not ShotConfig.FindEffect(data.Effect) then return end
  -- Este servidor já mostrou o próprio aviso, se ele também vale para o chat local
  local effect = assert(ShotConfig.FindEffect(data.Effect))
  if data.JobId == game.JobId and effect.chance <= AnnouncementsConfig.SERVER_CHANCE then return end
  AnnouncementsEvent:FireAllClients(data.Name, data.Effect, data.JobId ~= game.JobId)
end

return Public
