--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataStoreManager = require(ServerScriptService.Services.DataStoreManager)
local Currency = require(ServerScriptService.Services.Currency)
local Shoot = require(ServerScriptService.Services.Shoot)
local Upgrade = require(ServerScriptService.Services.Upgrade)
local Drinks = require(ServerScriptService.Services.Drinks)
local Accessories = require(ServerScriptService.Services.Accessories)
local Multipliers = require(ServerScriptService.Services.Multipliers)
local RebirthConfig = require(ReplicatedStorage:WaitForChild("RebirthConfig"))
local RemoteManager = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RemoteManager"))

local RebirthEvent = RemoteManager.GetEvent("RebirthEvent")

-- Evita spam do botão; o handler não usa yield, então dois pedidos nunca se sobrepõem
local REQUEST_COOLDOWN = 0.5
local nextRequestAt: { [Player]: number } = {}

local Local = {}
local Public = {}

function Public.Init()
  RebirthEvent.OnServerEvent:Connect(Local.Rebirth)
  Players.PlayerRemoving:Connect(function(player)
    nextRequestAt[player] = nil
  end)
end

-- O cliente só pede o Rebirth; quanto ele rende é sempre calculado aqui, pelo saldo real
function Local.Rebirth(player: Player)
  local now = os.clock()
  if now < (nextRequestAt[player] or 0) then return end
  nextRequestAt[player] = now + REQUEST_COOLDOWN

  local data = DataStoreManager.GetData(player)
  if not data then return end
  local multiplier = Upgrade.GetValue(data, "RebirthMultiplier") * Drinks.GetMultiplier(player, "Rebirth")
    * Accessories.GetMultiplier(player, "Rebirth") * Multipliers.Get(player, "Rebirth")
  if RebirthConfig.GetGain(data.leaderstats.Shoot, multiplier) < 1 then return end

  -- Bolas no ar são da rodada antiga: contam para este Rebirth e nenhuma paga depois do reset
  Shoot.PayPending(player)
  local gain = RebirthConfig.GetGain(data.leaderstats.Shoot, multiplier)

  -- Zera Shoot e upgrades de Shoot de uma vez. Ficam: ShotCount, WelcomeGiftGiven e os
  -- upgrades de Rebirth (RebirthUpgrades), que foram comprados com Rebirths
  Currency.Remove(player, "Shoot", data.leaderstats.Shoot)
  for _, upgrade in data.Upgrades do
    upgrade.Level = 0
    upgrade.Maxed = false
  end

  Currency.Add(player, "Rebirths", gain)
  DataStoreManager.AddLifetime(player, "RebirthCount", 1)

  Upgrade.SyncAll(player, data)
end

return Public
