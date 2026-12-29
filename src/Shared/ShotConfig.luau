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

local function getLayerModels(): { [number]: Instance }
  local models = {}
  local map = workspace:FindFirstChild("Map")
  for _, child in if map then map:GetChildren() else {} do
    local layer = child:GetAttribute("Layer")
    if child:IsA("Model") and type(layer) == "number" then models[layer] = child end
  end
  return models
end

local function isInZone(parent: Instance, position: Vector3): boolean
  for _, part in parent:GetChildren() do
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

-- Camada (trecho) da área de arremesso em que a posição está, ou nil fora de todas.
-- Camada 1: todo BasePart "ShootZone" direto no Workspace. Da 2 em diante: os que estão no Model da camada, em
-- Workspace.Map, com o atributo "Layer". Cada parte vale como uma caixa, mesmo que esteja girada
function ShotConfig.GetLayer(position: Vector3): number?
  if isInZone(workspace, position) then return 1 end
  for layer, model in getLayerModels() do
    if isInZone(model, position) then return layer end
  end
  return nil
end

-- A cesta de uma camada (nil se faltar no mapa ou, no cliente, se ainda não carregou)
function ShotConfig.GetBasket(layer: number): BasePart?
  local parent: Instance? = if layer == 1 then workspace else getLayerModels()[layer]
  local basket = parent and parent:FindFirstChild("Basket")
  return if basket and basket:IsA("BasePart") then basket else nil
end

return ShotConfig
