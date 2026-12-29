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
local Multipliers = require(ServerScriptService.Services.Multipliers)
local ShotConfig = require(ReplicatedStorage:WaitForChild("ShotConfig"))

local ShootEvent = RemoteManager.GetEvent("ShootEvent")
local RareAnnounceEvent = RemoteManager.GetEvent("RareAnnounceEvent")
local ShootRejectedEvent = RemoteManager.GetEvent("ShootRejectedEvent")

local BASKET_TIMEOUT = 15
-- Procurado no Start: se faltar no mapa, só o arremesso para, e os outros serviços carregam
local basket: BasePart? = nil

-- Folga para variação de latência, sem aumentar a taxa média de arremessos
local JITTER_TOLERANCE = 0.1
local nextShotAt: { [Player]: number } = {}
local random = Random.new()
-- Pagamentos de bolas que ainda estão no ar
local pending: { [Player]: { [{ amount: number }]: boolean } } = {}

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
  basket = Workspace:WaitForChild("Basket", BASKET_TIMEOUT) :: BasePart?
  if not basket then
    warn('Shoot: falta a peça "Basket" no Workspace; os arremessos estão desligados')
  end
end

function Local.onZone(player: Player): (boolean, Vector3)
  local character = player.Character
  if not character then return false, Vector3.zero end
  
  local HumanoidRootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart
  if not HumanoidRootPart then return false, Vector3.zero end
  local playerPos = HumanoidRootPart.Position

  return ShotConfig.IsInShootZone(playerPos), playerPos
end

function Local.Shoot(player: Player)
  local target = basket
  if not target then return end

  local now = os.clock()
  local allowedAt = nextShotAt[player] or now
  if now < allowedAt - JITTER_TOLERANCE then
    -- Avisa o cliente quanto falta, para ele não perder cliques em silêncio
    ShootRejectedEvent:FireClient(player, allowedAt - now)
    return
  end

  local onZone, playerPos = Local.onZone(player)
  if not onZone then return end
  local data = DataStoreManager.GetData(player)
  if not data then return end

  local cooldown = ShotConfig.COOLDOWN
    / (Local.getUpgradeValue(data, "ShootRate") * Accessories.GetMultiplier(player, "Rate")
      * Multipliers.Get(player, "Rate"))
  local balls = math.floor(Local.getUpgradeValue(data, "BasketAmount")
    * Monetization.GetMultiplier(player, "BallAmountMultiplier") + 1e-6)
  nextShotAt[player] = math.max(now, allowedAt) + cooldown

  -- Um sorteio por arremesso, não por bola
  local luck = Monetization.GetLuck(player, Local.getUpgradeValue(data, "ShootLuck") * Accessories.GetMultiplier(player, "Luck"))
  local rare = Local.rollRare(luck)

  -- Presente de boas-vindas: aparece como uma Lendária comum. Não substitui uma Mítica sorteada (fica para o próximo arremesso)
  data.ShotCount += 1
  player:SetAttribute("ShotCount", data.ShotCount)
  if not data.WelcomeGiftGiven and data.ShotCount >= ShotConfig.WELCOME_GIFT_SHOT
    and not (rare and rare.name == "Mitica") then
    rare = Local.findRare("Lendaria")
    data.WelcomeGiftGiven = true
  end

  local multiplier = if rare then rare.multiplier * Local.getUpgradeValue(data, "RareValue") else 1
  -- Shoot é sempre inteiro (a folga cobre o erro de ponto flutuante)
  local amount = math.floor(Local.getUpgradeValue(data, "ShootValue") * balls * multiplier
    * Local.getUpgradeValue(data, "ShootMultiplier") * Monetization.GetMultiplier(player, "ShootMultiplier")
    * Drinks.GetMultiplier(player, "Shoot") * Accessories.GetMultiplier(player, "Shoot")
    * Multipliers.Get(player, "Shoot") + 1e-6)

  -- O servidor paga sozinho quando a bola chegaria na cesta
  local _, flightTime = ShotConfig.GetFlightTimes(playerPos.Y, target.Position.Y)
  local payment = { amount = amount }
  pending[player] = pending[player] or {}
  pending[player][payment] = true
  task.delay(flightTime, Local.pay, player, payment)

  local rarity = if rare then rare.name else nil
  ShootEvent:FireClient(player, playerPos, balls, cooldown, rarity, amount)

  if rarity == "Mitica" then
    task.delay(flightTime, function()
      RareAnnounceEvent:FireAllClients(player.DisplayName)
    end)
  end
end

-- Paga uma única vez: ou quando a bola chega, ou antes de o perfil ser salvo na saída
function Local.pay(player: Player, payment: { amount: number })
  local payments = pending[player]
  if not payments or not payments[payment] then return end

  payments[payment] = nil
  Currency.Add(player, "Shoot", payment.amount)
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

-- Shoot por segundo clicando sem parar, sem contar cestas raras nem buffs temporários
function Public.GetIncome(player: Player, data: any): number
  local balls = math.floor(Local.getUpgradeValue(data, "BasketAmount")
    * Monetization.GetMultiplier(player, "BallAmountMultiplier") + 1e-6)
  return Local.getUpgradeValue(data, "ShootValue") * balls * Local.getUpgradeValue(data, "ShootMultiplier")
    * Monetization.GetMultiplier(player, "ShootMultiplier")
    * Accessories.GetMultiplier(player, "Shoot") * Multipliers.Get(player, "Shoot")
    * Local.getUpgradeValue(data, "ShootRate") * Accessories.GetMultiplier(player, "Rate")
    * Multipliers.Get(player, "Rate") / ShotConfig.COOLDOWN
end

function Local.getUpgradeValue(data, name: string): number
  local conf = UpgradeConfig[name]
  -- Upgrades de Rebirth ficam em outra tabela do perfil
  local state = if conf.Currency == "Rebirths" then data.RebirthUpgrades[name] else data.Upgrades[name]
  return conf.BaseValue + (conf.Increment * state.Level)
end

function Local.rollRare(luck: number)
  local roll = random:NextNumber()
  local threshold = 0

  for _, rare in ipairs(ShotConfig.RARE_BASKETS) do
    threshold += rare.chance * luck
    if roll < threshold then return rare end
  end

  return nil
end

function Local.findRare(name: string)
  for _, rare in ipairs(ShotConfig.RARE_BASKETS) do
    if rare.name == name then return rare end
  end
  return nil
end

return Public
