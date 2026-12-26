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

local DATA_STORE_KEY = 'Incremental_1'
if RunService:IsStudio() then
  DATA_STORE_KEY = 'development'
end

local PlayerStore = ProfileStore.New(DATA_STORE_KEY,ProfileConfig.DEFAULT_PLAYER_DATA)

local Local = {}
local Public = {}

local releaseCallbacks: { (Player) -> () } = {}

local Profiles = {} :: ProfileStore.Profile<ProfileConfig.PlayerData>

function Public.Init()
  Players.PlayerAdded:Connect(Local.LoadProfile)
  Players.PlayerRemoving:Connect(Local.RemoveProfile)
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
  local profile = PlayerStore:StartSessionAsync(`Player_{player.UserId}`, {
    Cancel = function()
      return player.Parent ~= Players
    end
  })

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

  if RunService:IsStudio() then
    print(Profiles[player].Data)
  end
end

-- Reconcile só adiciona campos; os que saíram do template precisam ser apagados à mão
function Local.RemoveObsoleteFields(data: any)
  for _, field in ProfileConfig.REMOVED_FIELDS do
    data[field] = nil
  end

  for _, upgrade in data.Upgrades do
    for _, field in ProfileConfig.REMOVED_UPGRADE_FIELDS do
      upgrade[field] = nil
    end
  end
end

-- Um upgrade cujo nível máximo diminuiu não pode continuar acima dele nos perfis antigos
function Local.ClampUpgradeLevels(data: any)
  for _, upgrades in { data.Upgrades, data.RebirthUpgrades } do
    for name, state in upgrades do
      local config = UpgradeConfig[name]
      if config and state.Level >= config.MaxLevel then
        state.Level = config.MaxLevel
        state.Maxed = true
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

function Public.GetData(player: Player): PlayerDataConfig.PlayerData?
  local profile = Profiles[player]
  if not profile then return nil end

  return profile.Data
end

return Public