--!strict
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Services = ServerScriptService.Services
local Currency = require(Services.Currency)
local DataStoreManager = require(Services.DataStoreManager)
local Shoot = require(Services.Shoot)
local LayersConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("LayersConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Guarda a camada liberada e paga as máquinas. O bloqueio do arremesso fica em Shoot, e o portão, no cliente.
-- Shoot não pode depender deste módulo (require circular): lê data.Layers direto.
-- Cliente -> servidor: ("Sync") ou ("Buy", máquina). Servidor -> cliente: LayersConfig.State
local LayersEvent = RemoteManager.GetEvent("LayersEvent")

local REQUEST_COOLDOWN = 0.2
local MACHINE_INTERVAL = 1 -- segundos entre dois pagamentos das máquinas
local nextRequestAt: { [Player]: number } = {}

local Local = {}
local Public = {}

function Public.Init()
  LayersEvent.OnServerEvent:Connect(Local.onRequest)
  DataStoreManager.OnLoaded(function(player)
    local data = DataStoreManager.GetData(player)
    if data then Local.send(player, data) end
  end)
  Players.PlayerRemoving:Connect(function(player)
    nextRequestAt[player] = nil
  end)
end

function Public.Start()
  while true do
    task.wait(MACHINE_INTERVAL)
    DataStoreManager.ForEachLoaded("Layers", Local.payMachines)
  end
end

-- As máquinas pagam em qualquer camada, com o jogador no servidor. Não contam no duelo do chefe
function Local.payMachines(player: Player, data: any)
  local share = 0
  for name, machine in LayersConfig.Machines do
    if data.Layers.Machines[name] then share += machine.Share end
  end
  local amount = math.floor(Shoot.GetIncome(player, data) * share * MACHINE_INTERVAL + 1e-6)
  if amount > 0 then Currency.Add(player, "Shoot", amount) end
end

function Local.buyMachine(player: Player, data: any, name: any)
  local machine = if type(name) == "string" then LayersConfig.Machines[name] else nil
  if not machine or data.Layers.Machines[name] or machine.Layer > data.Layers.Unlocked then return end
  if not Local.isNearMachine(player, name) then return end
  if Currency.Get(player, machine.Currency) < machine.Cost then return end

  -- Cobra e entrega sem yield no meio
  Currency.Remove(player, machine.Currency, machine.Cost)
  data.Layers.Machines[name] = true
end

-- Sem a máquina no mapa, ela não está à venda
function Local.isNearMachine(player: Player, name: string): boolean
  local character = player.Character
  local root = character and character:FindFirstChild("HumanoidRootPart")
  if not root or not root:IsA("BasePart") then return false end
  for _, model in CollectionService:GetTagged(LayersConfig.MACHINE_TAG) do
    if model:IsA("Model") and model:IsDescendantOf(Workspace) and model:GetAttribute("Machine") == name
      and (model:GetPivot().Position - root.Position).Magnitude <= LayersConfig.MACHINE_RANGE then
      return true
    end
  end
  return false
end

function Local.onRequest(player: Player, action: any, argument: any)
  local now = os.clock()
  if now < (nextRequestAt[player] or 0) then return end
  nextRequestAt[player] = now + REQUEST_COOLDOWN

  -- Com o perfil ainda carregando, OnLoaded envia o estado
  local data = DataStoreManager.GetData(player)
  if not data then return end

  if action == "Buy" then Local.buyMachine(player, data, argument) end
  Local.send(player, data)
end

function Public.IsUnlocked(player: Player, layer: number): boolean
  local data = DataStoreManager.GetData(player)
  return data ~= nil and layer <= data.Layers.Unlocked
end

-- Libera a próxima camada; é o que Bosses chama na vitória. Não pula camadas nem bloqueia de novo as antigas.
-- Retorna true se a camada está liberada no fim
function Public.Unlock(player: Player, layer: number): boolean
  local data = DataStoreManager.GetData(player)
  if not data then return false end
  if layer <= data.Layers.Unlocked then return true end
  if layer ~= data.Layers.Unlocked + 1 or not LayersConfig.Layers[layer] then return false end

  data.Layers.Unlocked = layer
  Local.send(player, data)
  return true
end

function Local.send(player: Player, data: any)
  LayersEvent:FireClient(player, { Unlocked = data.Layers.Unlocked, Machines = data.Layers.Machines })
end

return Public
