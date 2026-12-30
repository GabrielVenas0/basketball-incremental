--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Services = ServerScriptService.Services
local Balls = require(Services.Balls)
local Currency = require(Services.Currency)
local DataStoreManager = require(Services.DataStoreManager)
local Multipliers = require(Services.Multipliers)
local UpgradeTreeConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("UpgradeTreeConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Cliente -> servidor: ("Sync") ou ("Buy", nó). Servidor -> cliente: UpgradeTreeConfig.State
local UpgradeTreeEvent = RemoteManager.GetEvent("UpgradeTreeEvent")

local REQUEST_COOLDOWN = 0.2
local nextRequestAt: { [Player]: number } = {}

local Local = {}
local Public = {}

function Public.Init()
  UpgradeTreeEvent.OnServerEvent:Connect(Local.onRequest)
  DataStoreManager.OnLoaded(function(player)
    local data = DataStoreManager.GetData(player)
    if data then
      Local.refresh(player, data)
      Local.send(player, data)
    end
  end)
  Players.PlayerRemoving:Connect(function(player)
    nextRequestAt[player] = nil
  end)
end

function Local.onRequest(player: Player, action: any, argument: any)
  local now = os.clock()
  if now < (nextRequestAt[player] or 0) then return end
  nextRequestAt[player] = now + REQUEST_COOLDOWN

  -- Com o perfil ainda carregando, OnLoaded envia o estado
  local data = DataStoreManager.GetData(player)
  if not data then return end

  if action == "Buy" then Local.buy(player, data, argument) end
  Local.send(player, data)
end

function Local.buy(player: Player, data: any, nodeName: any)
  local node = if type(nodeName) == "string" then UpgradeTreeConfig.Nodes[nodeName] else nil
  if not node then return end

  local owned = data.UpgradeTree.Owned
  if owned[nodeName] or not UpgradeTreeConfig.IsAvailable(owned, nodeName) then return end
  if not Local.isNearPlate(player, nodeName) then return end
  if Currency.Get(player, node.Currency) < node.Cost then return end

  -- Cobra e entrega sem yield no meio
  Currency.Remove(player, node.Currency, node.Cost)
  owned[nodeName] = true
  Local.refresh(player, data)
  Balls.Refresh(player) -- o nó pode dar uma bola
end

-- Sem placa no mapa, o nó não está à venda
function Local.isNearPlate(player: Player, nodeName: string): boolean
  local character = player.Character
  local root = character and character:FindFirstChild("HumanoidRootPart")
  if not root or not root:IsA("BasePart") then return false end
  for _, plate in CollectionService:GetTagged(UpgradeTreeConfig.PLATE_TAG) do
    if plate:IsA("BasePart") and plate:IsDescendantOf(Workspace) and plate:GetAttribute("Node") == nodeName
      and (plate.Position - root.Position).Magnitude <= UpgradeTreeConfig.PLATE_RANGE then
      return true
    end
  end
  return false
end

-- Aplica os bônus dos nós comprados. O atributo AutoShootUnlocked liga o arremesso automático no cliente
function Local.refresh(player: Player, data: any)
  local totals = { Shoot = 1, Rate = 1, Rebirth = 1 }
  local autoShoot = false
  for nodeName, node in UpgradeTreeConfig.Nodes do
    if data.UpgradeTree.Owned[nodeName] then
      for stat, value in (node.Bonus or {}) :: { [string]: number } do
        totals[stat] *= value
      end
      autoShoot = autoShoot or node.Unlocks == "AutoShoot"
    end
  end
  Multipliers.Set(player, "UpgradeTree", totals :: any)
  player:SetAttribute("AutoShootUnlocked", autoShoot)
end

function Local.send(player: Player, data: any)
  UpgradeTreeEvent:FireClient(player, { Owned = data.UpgradeTree.Owned })
end

return Public
