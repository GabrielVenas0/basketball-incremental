--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packages = ReplicatedStorage:WaitForChild("Packages")
local Configs = ReplicatedStorage:WaitForChild("Configs")

local PlayerDataConfig = require(ReplicatedStorage.Configs.PlayerDataConfig)
local ProfileStore = require(Packages:WaitForChild("ProfileStore")) 
local ProfileConfig = require(Configs:WaitForChild("PlayerDataConfig"))
local UpgradeConfig = require(Configs:WaitForChild("UpgradeConfig"))
local SettingsConfig = require(ReplicatedStorage:WaitForChild("SettingsConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local DATA_STORE_KEY = 'Incremental_1'
if RunService:IsStudio() then
  DATA_STORE_KEY = 'development'
end

local PlayerStore = ProfileStore.New(DATA_STORE_KEY,ProfileConfig.DEFAULT_PLAYER_DATA)

local Local = {}
local Public = {}

local loadedCallbacks: { (Player) -> () } = {}
local releaseCallbacks: { (Player) -> () } = {}

-- Jogadores com o perfil sendo carregado
local loading: { [Player]: boolean } = {}

local Profiles = {} :: ProfileStore.Profile<ProfileConfig.PlayerData>

function Public.Init()
  Players.PlayerAdded:Connect(Local.LoadProfile)
  Players.PlayerRemoving:Connect(Local.RemoveProfile)
  RemoteManager.GetEvent("SettingsEvent").OnServerEvent:Connect(Local.SaveSetting)
end

function Public.Start()
  for _, player in Players:GetPlayers() do
		task.spawn(Local.LoadProfile, player)
	end
end

function Local.CreateLeaderstats(player: Player)
  local profile = Profiles[player]
  if not profile then return end

  local data = profile.Data
  if not data then return end

  local leaderstats = Instance.new("Folder")
  leaderstats.Name = "leaderstats"

  local shoot = Instance.new("NumberValue")
  shoot.Name = "Shoot"
  shoot.Value = data.leaderstats.Shoot
  shoot.Parent = leaderstats
  
  leaderstats.Parent = player
end

function Local.LoadProfile(player: Player)
  -- PlayerAdded e Start podem pegar o mesmo jogador; uma segunda sessão derrubaria a primeira
  if loading[player] or Profiles[player] then return end
  loading[player] = true

  local profile = PlayerStore:StartSessionAsync(`Player_{player.UserId}`, {
    Cancel = function()
      return player.Parent ~= Players
    end
  })

  loading[player] = nil

  if profile == nil then
    return player:Kick('Profile failed to load. Please rejoin.')
  end

  profile:AddUserId(player.UserId)
  profile:Reconcile()
  Local.RemoveObsoleteFields(profile.Data)
  Local.ClampUpgradeLevels(profile.Data)

  -- Dispara antes do último salvamento: saída do jogador ou desligamento do servidor
  profile.OnLastSave:Connect(function()
    for _, callback in releaseCallbacks do
      local success, err = pcall(callback, player)
      if not success then warn("Erro antes de salvar o perfil: " .. tostring(err)) end
    end
  end)

  profile.OnSessionEnd:Connect(function()
    Profiles[player] = nil
    player:Kick('Profile session ended. Please rejoin.')
  end)

  if player.Parent ~= Players then
		profile:EndSession()
		return
	end
  
  Profiles[player] = profile
  Local.CreateLeaderstats(player)
  -- Atributo replicado para as UIs de Rebirth; fora do leaderstats, que mostra só o Shoot
  -- (o Currency o mantém em dia depois)
  player:SetAttribute("Rebirths", profile.Data.Rebirths)
  player:SetAttribute("ShotCount", profile.Data.ShotCount)
  for field, value in profile.Data.Lifetime :: any do
    player:SetAttribute(field, math.floor(value))
  end
  for name in SettingsConfig do
    player:SetAttribute(name, (profile.Data.Settings :: any)[name])
  end

  for _, callback in loadedCallbacks do
    local success, err = pcall(callback, player)
    if not success then warn("Erro depois de carregar o perfil: " .. tostring(err)) end
  end

  if RunService:IsStudio() then
    print(Profiles[player].Data)
  end
end

-- O nome e o valor vêm do cliente: só aceita opções conhecidas, do tipo certo
function Local.SaveSetting(player: Player, name: unknown, value: unknown)
  if type(name) ~= "string" then return end
  local default = SettingsConfig[name]
  if default == nil or type(value) ~= type(default) then return end
  if type(value) == "number" then
    if value ~= value then return end -- NaN não pode ir para o DataStore
    value = math.clamp(value, 0, 1)
  end

  local data = Public.GetData(player)
  if not data then return end
  (data.Settings :: any)[name] = value
  player:SetAttribute(name, value)
end

-- Reconcile só adiciona campos; os que saíram do template precisam ser apagados à mão
function Local.RemoveObsoleteFields(data: any)
  -- Campo renomeado: guarda o valor antes de apagar
  if data.WelcomeGiftGiven ~= nil then
    data.Warmup = data.Warmup or data.WelcomeGiftGiven
    data.WelcomeGiftGiven = nil
  end

  for _, field in ProfileConfig.REMOVED_FIELDS do
    data[field] = nil
  end

  for _, name in ProfileConfig.REMOVED_REBIRTH_UPGRADES do
    data.RebirthUpgrades[name] = nil
  end

  for _, upgrade in data.Upgrades do
    for _, field in ProfileConfig.REMOVED_UPGRADE_FIELDS do
      upgrade[field] = nil
    end
  end
end

-- O nível máximo pode ter mudado desde o último salvamento: corta o que passou dele e recalcula Maxed,
-- para liberar de novo a compra quando o máximo aumenta
function Local.ClampUpgradeLevels(data: any)
  for _, upgrades in { data.Upgrades, data.RebirthUpgrades } do
    for name, state in upgrades do
      local config = UpgradeConfig[name]
      if config then
        state.Level = math.min(state.Level, config.MaxLevel)
        state.Maxed = state.Level >= config.MaxLevel
      end
    end
  end
end

function Local.RemoveProfile(player: Player)
  local profile = Profiles[player]
  if profile then
    profile:EndSession()
  end
end

-- Chamado assim que o perfil fica disponível. O callback não pode usar yield
function Public.OnLoaded(callback: (Player) -> ())
  table.insert(loadedCallbacks, callback)
end

-- Chama `callback` para cada jogador com perfil carregado. O erro de um jogador vira um aviso e não
-- interrompe os outros, nem o loop de quem chamou
function Public.ForEachLoaded(label: string, callback: (Player, any) -> ())
  for _, player in Players:GetPlayers() do
    local data = Public.GetData(player)
    if data then
      local success, err = pcall(callback, player, data)
      if not success then warn(`{label}: erro com {player.Name}: {tostring(err)}`) end
    end
  end
end

-- Última chance de alterar os dados. O callback não pode usar yield
function Public.OnBeforeRelease(callback: (Player) -> ())
  table.insert(releaseCallbacks, callback)
end

-- Salva e espera até `isSaved` ser verdadeiro para os dados que chegaram ao DataStore (yield).
-- Profile:Save() não espera a gravação; LastSavedData só muda quando ela dá certo.
-- Retorna false se não deu para confirmar dentro de `timeout`
function Public.ConfirmSaved(player: Player, isSaved: (any) -> boolean, timeout: number): boolean
  local profile = Profiles[player]
  if not profile then return false end
  if isSaved(profile.LastSavedData) then return true end

  if profile:IsActive() then
    profile:Save()
  end

  local deadline = os.clock() + timeout
  while os.clock() < deadline do
    task.wait(0.2)
    if isSaved(profile.LastSavedData) then return true end
  end
  return false
end

-- Soma num total permanente (Lifetime) e publica o valor como atributo
function Public.AddLifetime(player: Player, field: string, amount: number)
  local data = Public.GetData(player)
  if not data then return end

  local lifetime = data.Lifetime :: any
  lifetime[field] += amount
  player:SetAttribute(field, math.floor(lifetime[field]))
end

function Public.GetData(player: Player): PlayerDataConfig.PlayerData?
  local profile = Profiles[player]
  if not profile then return nil end

  return profile.Data
end

return Public