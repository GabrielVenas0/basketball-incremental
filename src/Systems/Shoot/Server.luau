--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local UpgradeConfig = require(ReplicatedStorage.Configs.UpgradeConfig)
local DataStoreManager = require(ServerScriptService.Services.DataStoreManager) 
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))
local Currency = require(ServerScriptService.Services.Currency)
local Monetization = require(ServerScriptService.Services.Monetization)
local Drinks = require(ServerScriptService.Services.Drinks)
local Accessories = require(ServerScriptService.Services.Accessories)
local Announcements = require(ServerScriptService.Services.Announcements)
local Balls = require(ServerScriptService.Services.Balls)
local Multipliers = require(ServerScriptService.Services.Multipliers)
local LayersConfig = require(ReplicatedStorage.Configs.LayersConfig)
local ShotConfig = require(ReplicatedStorage:WaitForChild("ShotConfig"))

-- Servidor -> cliente: (posição, bolas, cooldown, { [efeito]: quantas bolas }, Shoot ganho, bola em uso)
local ShootEvent = RemoteManager.GetEvent("ShootEvent")
local ShootRejectedEvent = RemoteManager.GetEvent("ShootRejectedEvent")

local BASKET_TIMEOUT = 15

-- Uma única vez por jogador. Não aparece para o cliente: não citar em textos nem em configs compartilhadas
local WARMUP_SHOT = 20
local WARMUP_EFFECT = "Toxic"

-- Folga para variação de latência, sem aumentar a taxa média de arremessos
local JITTER_TOLERANCE = 0.1
local nextShotAt: { [Player]: number } = {}
local random = Random.new()
-- Pagamentos de bolas que ainda estão no ar
local pending: { [Player]: { [{ amount: number }]: boolean } } = {}

local scoredCallbacks: { (Player, number) -> () } = {}

local Local = {}
local Public = {}

function Public.Init()
  ShootEvent.OnServerEvent:Connect(Local.Shoot)
  Players.PlayerRemoving:Connect(function(player)
    nextShotAt[player] = nil
  end)
  DataStoreManager.OnBeforeRelease(Local.payPending)
end

function Public.Start()
  if not Workspace:WaitForChild("Basket", BASKET_TIMEOUT) then
    warn('Shoot: falta a peça "Basket" no Workspace; os arremessos da camada 1 estão desligados')
  end
end

-- Camada em que o jogador está arremessando (nil fora das áreas) e a posição dele
function Local.getSpot(player: Player): (number?, Vector3)
  local character = player.Character
  if not character then return nil, Vector3.zero end
  
  local HumanoidRootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart
  if not HumanoidRootPart then return nil, Vector3.zero end
  local playerPos = HumanoidRootPart.Position

  return ShotConfig.GetLayer(playerPos), playerPos
end

function Local.Shoot(player: Player)
  local now = os.clock()
  local allowedAt = nextShotAt[player] or now
  if now < allowedAt - JITTER_TOLERANCE then
    -- Avisa o cliente quanto falta, para ele não perder cliques em silêncio
    ShootRejectedEvent:FireClient(player, allowedAt - now)
    return
  end

  local layer, playerPos = Local.getSpot(player)
  if not layer then return end
  local target = ShotConfig.GetBasket(layer)
  if not target then return end
  local data = DataStoreManager.GetData(player)
  if not data then return end
  -- O portão é só visual: numa camada bloqueada, o arremesso não vale
  if layer > data.Layers.Unlocked then return end

  local cooldown = ShotConfig.COOLDOWN
    / (Local.getUpgradeValue(data, "ShootRate") * Accessories.GetMultiplier(player, "Rate")
      * Multipliers.Get(player, "Rate"))
  local balls = math.floor(Local.getUpgradeValue(data, "BasketAmount")
    * Monetization.GetMultiplier(player, "BallAmountMultiplier") + 1e-6)
  nextShotAt[player] = math.max(now, allowedAt) + cooldown

  local luck = Monetization.GetLuck(player, Local.getUpgradeValue(data, "ShootLuck")
    * Accessories.GetMultiplier(player, "Luck") * Balls.GetMultiplier(player, "Luck"))
  local effects = ShotConfig.RollEffects(luck, balls, random)

  data.ShotCount += 1
  player:SetAttribute("ShotCount", data.ShotCount)
  if not data.Warmup and data.ShotCount >= WARMUP_SHOT then
    data.Warmup = Local.promoteBall(effects, balls)
  end

  -- Cada bola vale 1, ou o multiplicador do efeito dela
  local rareValue = Local.getUpgradeValue(data, "RareValue")
  local ballsValue, effectBalls = balls, 0
  for name, count in effects do
    local effect = assert(ShotConfig.FindEffect(name))
    ballsValue += count * (effect.multiplier * rareValue - 1)
    effectBalls += count
  end
  if effectBalls > 0 then DataStoreManager.AddLifetime(player, "RareBaskets", effectBalls) end

  -- Shoot é sempre inteiro (a folga cobre o erro de ponto flutuante)
  local amount = math.floor(Local.getUpgradeValue(data, "ShootValue") * ballsValue
    * Local.getUpgradeValue(data, "ShootMultiplier") * Monetization.GetMultiplier(player, "ShootMultiplier")
    * Drinks.GetMultiplier(player, "Shoot") * Accessories.GetMultiplier(player, "Shoot")
    * Balls.GetMultiplier(player, "Shoot")
    * Multipliers.Get(player, "Shoot") * LayersConfig.Layers[layer].ShootMultiplier + 1e-6)

  -- O servidor paga sozinho quando a bola chegaria na cesta
  local _, flightTime = ShotConfig.GetFlightTimes(playerPos.Y, target.Position.Y)
  local payment = { amount = amount }
  pending[player] = pending[player] or {}
  pending[player][payment] = true
  task.delay(flightTime, Local.pay, player, payment)

  ShootEvent:FireClient(player, playerPos, balls, cooldown, effects, amount, Balls.GetActive(player))

  -- Só o efeito mais raro do arremesso é anunciado, quando a bola chega
  for _, effect in ShotConfig.EFFECTS do
    if effects[effect.name] then
      task.delay(flightTime, Announcements.Announce, player, effect.name)
      break
    end
  end
end

-- Paga uma única vez: ou quando a bola chega, ou antes de o perfil ser salvo na saída
function Local.pay(player: Player, payment: { amount: number })
  local payments = pending[player]
  if not payments or not payments[payment] then return end

  payments[payment] = nil
  Currency.Add(player, "Shoot", payment.amount)
  DataStoreManager.AddLifetime(player, "BasketShoot", payment.amount)
  for _, callback in scoredCallbacks do
    callback(player, payment.amount)
  end
end

-- Chamado a cada arremesso pago, com o Shoot ganho. O callback não pode usar yield
function Public.OnScored(callback: (Player, number) -> ())
  table.insert(scoredCallbacks, callback)
end

function Local.payPending(player: Player)
  for payment in pairs(pending[player] or {}) do
    Local.pay(player, payment)
  end
  pending[player] = nil
end

-- Paga já as bolas que ainda estão no ar; o Rebirth usa isso para fechar a rodada antiga
function Public.PayPending(player: Player)
  Local.payPending(player)
end

-- Shoot por segundo clicando sem parar, sem contar efeitos, buffs temporários nem a camada
function Public.GetIncome(player: Player, data: any): number
  local balls = math.floor(Local.getUpgradeValue(data, "BasketAmount")
    * Monetization.GetMultiplier(player, "BallAmountMultiplier") + 1e-6)
  return Local.getUpgradeValue(data, "ShootValue") * balls * Local.getUpgradeValue(data, "ShootMultiplier")
    * Monetization.GetMultiplier(player, "ShootMultiplier")
    * Accessories.GetMultiplier(player, "Shoot") * Balls.GetMultiplier(player, "Shoot")
    * Multipliers.Get(player, "Shoot") * Local.getUpgradeValue(data, "ShootRate")
    * Accessories.GetMultiplier(player, "Rate") * Multipliers.Get(player, "Rate") / ShotConfig.COOLDOWN
end

function Local.getUpgradeValue(data, name: string): number
  local conf = UpgradeConfig[name]
  -- Upgrades de Rebirth ficam em outra tabela do perfil
  local state = if conf.Currency == "Rebirths" then data.RebirthUpgrades[name] else data.Upgrades[name]
  return conf.BaseValue + (conf.Increment * state.Level)
end

-- Troca a bola menos rara do arremesso pelo efeito WARMUP_EFFECT. Retorna false se todas já são tão raras
-- quanto ele: fica para o próximo arremesso
function Local.promoteBall(effects: { [string]: number }, balls: number): boolean
  local plain = balls
  for _, count in effects do
    plain -= count
  end
  if plain <= 0 then
    local lowest: string? = nil
    for index = #ShotConfig.EFFECTS, 1, -1 do
      local name = ShotConfig.EFFECTS[index].name
      if name == WARMUP_EFFECT then return false end
      if effects[name] then
        lowest = name
        break
      end
    end
    if not lowest then return false end
    effects[lowest] = if effects[lowest] > 1 then effects[lowest] - 1 else nil :: any
  end
  effects[WARMUP_EFFECT] = (effects[WARMUP_EFFECT] or 0) + 1
  return true
end

return Public
