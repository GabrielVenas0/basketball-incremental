--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataStoreManager = require(ServerScriptService.Services.DataStoreManager)
local DrinksConfig = require(ReplicatedStorage:WaitForChild("DrinksConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

-- Cliente -> servidor: ("Sync") ou ("Use", nome). Servidor -> cliente: DrinksConfig.State
local DrinksEvent = RemoteManager.GetEvent("DrinksEvent")

local REQUEST_COOLDOWN = 0.15
local TICK = 1

-- Multiplicador em vigor por buff. A entrada só existe depois de o perfil carregar
local multipliers: { [Player]: { [string]: number } } = {}
local nextRequestAt: { [Player]: number } = {}
local changedCallbacks: { (Player) -> () } = {}

local Local = {}
local Public = {}

-- O Monetization troca por IsPaidRandomRestricted (ele já depende deste serviço).
-- Onde itens aleatórios pagos são restritos, sorte não tem efeito
Public.IsLuckRestricted = function(_player: Player): boolean
  return true
end

function Public.Init()
  DrinksEvent.OnServerEvent:Connect(Local.onRequest)
  Players.PlayerRemoving:Connect(function(player)
    multipliers[player] = nil
    nextRequestAt[player] = nil
  end)
end

function Public.Start()
  local last = os.clock()
  while true do
    task.wait(TICK)
    local now = os.clock()
    for _, player in Players:GetPlayers() do
      Local.tick(player, now - last)
    end
    last = now
  end
end

-- Multiplicador do drink ativo (1 sem nenhum)
function Public.GetMultiplier(player: Player, buff: DrinksConfig.Buff): number
  local current = multipliers[player]
  return if current then current[buff] or 1 else 1
end

-- Chamado quando um multiplicador começa, muda ou termina
function Public.OnChanged(callback: (Player) -> ())
  table.insert(changedCallbacks, callback)
end

function Public.Give(player: Player, name: string, count: number)
  local data = DataStoreManager.GetData(player)
  if not data then return end

  local drink = DrinksConfig.Drinks[name]
  if drink.Buff == "Luck" and Public.IsLuckRestricted(player) then
    -- Não serviria para nada nesta conta: entrega o de Shoot do mesmo tier
    name = "ShootDrink" .. drink.Tier
  end

  local owned = data.Drinks.Owned
  owned[name] = (owned[name] or 0) + count
  Local.send(player, data)
end

function Local.onRequest(player: Player, action: any, name: any)
  local now = os.clock()
  if now < (nextRequestAt[player] or 0) then return end
  nextRequestAt[player] = now + REQUEST_COOLDOWN

  -- Com o perfil ainda carregando, o primeiro tick envia o estado
  local data = DataStoreManager.GetData(player)
  if not data then return end

  if action == "Use" then
    Local.use(player, data, name)
  end
  Local.send(player, data)
end

function Local.use(player: Player, data: any, name: any)
  local drink = if type(name) == "string" then DrinksConfig.Drinks[name] else nil
  if not drink then return end
  if drink.Buff == "Luck" and Public.IsLuckRestricted(player) then return end

  local owned, active = data.Drinks.Owned, data.Drinks.Active
  local count = owned[name] or 0
  if count < 1 then return end

  owned[name] = if count > 1 then count - 1 else nil
  active[name] = (active[name] or 0) + DrinksConfig.DURATION
  Local.refresh(player, data)
end

-- Só o drink em vigor de cada buff gasta tempo
function Local.tick(player: Player, elapsed: number)
  local data = DataStoreManager.GetData(player)
  if not data then return end

  if not multipliers[player] then
    Local.refresh(player, data)
    Local.send(player, data)
    return
  end

  local active = data.Drinks.Active
  local ended = false
  for _, buff in DrinksConfig.Buffs do
    local name = DrinksConfig.GetCurrent(active, buff)
    if name then
      active[name] -= elapsed
      if active[name] <= 0 then
        active[name] = nil
        ended = true
      end
    end
  end

  if ended then
    Local.refresh(player, data)
    Local.send(player, data)
  end
end

-- Recalcula os multiplicadores e publica como atributos (Drink<Buff>), lidos pelas UIs
function Local.refresh(player: Player, data: any)
  local current = multipliers[player] or {}
  local changed = false
  for _, buff in DrinksConfig.Buffs do
    local name = DrinksConfig.GetCurrent(data.Drinks.Active, buff)
    local value = if name then DrinksConfig.Drinks[name].Multiplier else 1
    if current[buff] ~= value then
      current[buff] = value
      changed = true
      player:SetAttribute("Drink" .. buff, value)
    end
  end
  multipliers[player] = current

  if changed then
    for _, callback in changedCallbacks do
      task.spawn(callback, player)
    end
  end
end

function Local.send(player: Player, data: any)
  DrinksEvent:FireClient(player, { Owned = data.Drinks.Owned, Active = data.Drinks.Active })
end

return Public
