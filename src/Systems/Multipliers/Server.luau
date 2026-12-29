--!strict
-- Ponto único dos multiplicadores permanentes de UpgradeTree, Layers e Bosses. Cada sistema registra os
-- seus com Set; Shoot (arremesso e GetIncome) e Rebirth só leem com Get.
-- Este módulo não depende dos sistemas que o usam, para não criar require circular
local Players = game:GetService("Players")

-- Shoot: Shoot por arremesso. Rate: velocidade de arremesso. Rebirth: Rebirths ganhos.
-- Sorte fica de fora: ela passa por Monetization.GetLuck, por causa da restrição de item aleatório pago
export type Stat = "Shoot" | "Rate" | "Rebirth"
export type Values = { [Stat]: number }

local STATS: { Stat } = { "Shoot", "Rate", "Rebirth" }

local sources: { [Player]: { [string]: Values } } = {}

local Public = {}

function Public.Init()
  Players.PlayerRemoving:Connect(function(player)
    sources[player] = nil
  end)
end

-- Substitui todos os multiplicadores de `source` (ex.: "UpgradeTree"). Stat ausente vale 1.
-- Chame no DataStoreManager.OnLoaded e sempre que o valor mudar
function Public.Set(player: Player, source: string, values: Values)
  if player.Parent ~= Players then return end

  local playerSources = sources[player] or {}
  sources[player] = playerSources
  playerSources[source] = table.clone(values)

  -- Atributos Bonus<Stat>, lidos pelas UIs (BonusRebirth entra no ganho mostrado no RebirthBoard)
  for _, stat in STATS do
    player:SetAttribute("Bonus" .. stat, Public.Get(player, stat))
  end
end

-- Produto de todas as fontes (1 sem nenhuma)
function Public.Get(player: Player, stat: Stat): number
  local total = 1
  for _, values in sources[player] or {} do
    total *= values[stat] or 1
  end
  return total
end

return Public
