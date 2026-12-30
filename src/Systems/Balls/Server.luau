--!strict
-- Bola em uso e os multiplicadores dela. A compra é do Upgrade (Golden) e da UpgradeTree (Diamond), que
-- chamam Refresh; este módulo só lê o perfil, para não criar require circular.
-- Para o jogador escolher a bola, basta gravar data.Balls.Equipped e chamar Refresh
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataStoreManager = require(ServerScriptService.Services.DataStoreManager)
local BallsConfig = require(ReplicatedStorage:WaitForChild("BallsConfig"))

local changedCallbacks: { (Player) -> () } = {}

local Local = {}
local Public = {}

function Public.Init()
  DataStoreManager.OnLoaded(Public.Refresh)
end

function Local.owns(data: any, name: string): boolean
  local ball = BallsConfig.Balls[name]
  if not ball then return false end
  if ball.Upgrade then
    local upgrade = data.RebirthUpgrades[ball.Upgrade]
    return upgrade ~= nil and upgrade.Level > 0
  end
  return ball.Node == nil or data.UpgradeTree.Owned[ball.Node] == true
end

-- A bola escolhida, se o jogador ainda a tem; senão, a melhor
function Public.GetActive(player: Player): string
  local data = DataStoreManager.GetData(player) :: any
  if not data then return BallsConfig.DEFAULT end
  if Local.owns(data, data.Balls.Equipped) then return data.Balls.Equipped end

  for index = #BallsConfig.Order, 1, -1 do
    if Local.owns(data, BallsConfig.Order[index]) then return BallsConfig.Order[index] end
  end
  return BallsConfig.DEFAULT
end

-- Quem usa "Luck" passa o valor por Monetization.GetLuck (restrição de item aleatório pago)
function Public.GetMultiplier(player: Player, stat: BallsConfig.Stat): number
  return (BallsConfig.Balls[Public.GetActive(player)] :: any)[stat]
end

-- Publica a bola em uso para as UIs. Chame quando a posse ou a escolha mudar
function Public.Refresh(player: Player)
  player:SetAttribute("Ball", Public.GetActive(player))
  player:SetAttribute("BallShoot", Public.GetMultiplier(player, "Shoot"))
  for _, callback in changedCallbacks do
    callback(player)
  end
end

function Public.OnChanged(callback: (Player) -> ())
  table.insert(changedCallbacks, callback)
end

return Public
