--!strict
-- Regras do arremesso usadas pelo servidor e pelo cliente

local ShotConfig = {}

ShotConfig.COOLDOWN = 1 -- segundos entre arremessos
ShotConfig.GRAVITY = 40
ShotConfig.ARC_HEIGHT = 6 -- altura do arco acima da cesta (baixo e rápido: a bola fica na tela)

-- Da mais rara para a mais comum. `chance` é a chance base por arremesso
ShotConfig.RARE_BASKETS = {
  { name = "Mitica", chance = 1 / 10000, multiplier = 500 },
  { name = "Lendaria", chance = 1 / 2500, multiplier = 50 },
  { name = "Epica", chance = 1 / 500, multiplier = 25 },
  { name = "Perfeita", chance = 1 / 20, multiplier = 3 },
}

export type Outcome = { name: string, multiplier: number, percent: number }

-- Todos os resultados possíveis de um arremesso com essa sorte, do mais comum ao mais raro.
-- As porcentagens somam 100 (contas em unidades de 0,0001%, para não acumular erro).
-- Mesma regra do sorteio no servidor: chance de cada cesta = chance base x sorte
function ShotConfig.GetOdds(luck: number): { Outcome }
  local outcomes: { Outcome } = {}
  local rareUnits = 0
  for _, rare in ShotConfig.RARE_BASKETS do
    local units = math.floor(rare.chance * luck * 1000000 + 0.5)
    rareUnits += units
    table.insert(outcomes, 1, { name = rare.name, multiplier = rare.multiplier, percent = units / 10000 })
  end
  table.insert(outcomes, 1, { name = "Normal", multiplier = 1, percent = (1000000 - rareUnits) / 10000 })
  return outcomes
end

-- Lendária garantida neste arremesso, uma única vez por jogador
ShotConfig.WELCOME_GIFT_SHOT = 20

-- Retorna o tempo de subida e o tempo total de voo da bola
function ShotConfig.GetFlightTimes(startY: number, basketY: number): (number, number)
  local maxHeight = math.max(basketY + ShotConfig.ARC_HEIGHT, startY)
  local riseTime = math.sqrt((2 * (maxHeight - startY)) / ShotConfig.GRAVITY)
  local descentTime = math.sqrt((2 * (maxHeight - basketY)) / ShotConfig.GRAVITY)

  return riseTime, riseTime + descentTime
end

-- A área de arremesso pode ter várias partes: todo BasePart chamado "ShootZone" no Workspace.
-- Cada uma vale como uma caixa, mesmo que esteja girada
function ShotConfig.IsInShootZone(position: Vector3): boolean
  for _, part in workspace:GetChildren() do
    if part.Name == "ShootZone" and part:IsA("BasePart") then
      local offset = part.CFrame:PointToObjectSpace(position)
      local half = part.Size / 2
      if math.abs(offset.X) <= half.X and math.abs(offset.Y) <= half.Y and math.abs(offset.Z) <= half.Z then
        return true
      end
    end
  end
  return false
end

return ShotConfig
