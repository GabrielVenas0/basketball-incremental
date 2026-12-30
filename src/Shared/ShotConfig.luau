--!strict
-- Regras do arremesso usadas pelo servidor e pelo cliente

local ShotConfig = {}

ShotConfig.COOLDOWN = 1 -- segundos entre arremessos
ShotConfig.GRAVITY = 40
ShotConfig.ARC_HEIGHT = 6 -- altura do arco acima da cesta (baixo e rápido: a bola fica na tela)

export type Effect = { name: string, chance: number, multiplier: number }
export type Outcome = { name: string, multiplier: number, percent: number }

-- Efeitos sorteados para cada bola, do mais raro ao mais comum. `chance` é a chance base por bola;
-- o multiplicador vale só para a bola sorteada. O visual fica em ReplicatedStorage.BallVisuals.Effects
ShotConfig.EFFECTS = {
  { name = "Cosmic", chance = 1 / 10_000_000, multiplier = 1333 },
  { name = "Rainbow", chance = 1 / 675_000, multiplier = 500 },
  { name = "Galaxy", chance = 1 / 25_000, multiplier = 100 },
  { name = "Toxic", chance = 1 / 1_500, multiplier = 25 },
  { name = "Flaming", chance = 1 / 300, multiplier = 10 },
  { name = "Shiny", chance = 1 / 50, multiplier = 3 },
} :: { Effect }

function ShotConfig.FindEffect(name: string): Effect?
  for _, effect in ShotConfig.EFFECTS do
    if effect.name == name then return effect end
  end
  return nil
end

-- Chance de cada efeito com essa sorte, na ordem de EFFECTS. O mais raro tem prioridade: quando a soma
-- passaria de 100%, quem perde é o mais comum. É a única regra de chance: o sorteio e os painéis usam esta
function ShotConfig.GetChances(luck: number): { number }
  local chances = {}
  local left = 1
  for index, effect in ShotConfig.EFFECTS do
    local chance = math.min(effect.chance * luck, left)
    left -= chance
    chances[index] = chance
  end
  return chances
end

-- Todos os resultados possíveis de uma bola com essa sorte, do mais comum ao mais raro (somam 100%)
function ShotConfig.GetOdds(luck: number): { Outcome }
  local outcomes: { Outcome } = {}
  local normal = 1
  for index, chance in ShotConfig.GetChances(luck) do
    local effect = ShotConfig.EFFECTS[index]
    normal -= chance
    table.insert(outcomes, 1, { name = effect.name, multiplier = effect.multiplier, percent = chance * 100 })
  end
  table.insert(outcomes, 1, { name = "Normal", multiplier = 1, percent = math.max(normal, 0) * 100 })
  return outcomes
end

-- Texto de uma porcentagem: 4 casas, ou 3 algarismos significativos nas muito pequenas (0.0000148%).
-- Nunca mostra 0% para uma chance que existe
function ShotConfig.FormatPercent(percent: number): string
  local decimals = 4
  if percent > 0 and percent < 0.1 then
    decimals = math.max(4, 2 - math.floor(math.log10(percent)))
  end
  local text = string.format(`%.{decimals}f`, percent)
  text = string.gsub(text, "0+$", "")
  text = string.gsub(text, "%.$", "")
  return text .. "%"
end

-- Quantas de `trials` tentativas dão certo. Exato (binomial por inversão), com custo quase fixo: a soma
-- é dividida em blocos de poucos acertos esperados, em vez de um sorteio por tentativa
local BLOCK_HITS = 30
local function rollCount(trials: number, chance: number, random: Random): number
  if trials <= 0 or chance <= 0 then return 0 end
  if chance >= 1 then return trials end
  if chance > 0.5 then return trials - rollCount(trials, 1 - chance, random) end

  local block = math.max(1, math.floor(BLOCK_HITS / chance))
  local hits = 0
  while trials > 0 do
    local size = math.min(trials, block)
    trials -= size
    local odds = chance / (1 - chance)
    local probability = (1 - chance) ^ size
    local roll = random:NextNumber()
    local count = 0
    while roll >= probability and count < size do
      roll -= probability
      count += 1
      probability *= odds * (size - count + 1) / count
    end
    hits += count
  end
  return hits
end

-- Sorteia os efeitos de `balls` bolas de uma vez. Retorna só quantas bolas saíram com cada efeito
function ShotConfig.RollEffects(luck: number, balls: number, random: Random): { [string]: number }
  local counts: { [string]: number } = {}
  local left, leftChance = balls, 1
  for index, chance in ShotConfig.GetChances(luck) do
    if left <= 0 or leftChance <= 0 then break end
    local count = rollCount(left, math.min(chance / leftChance, 1), random)
    if count > 0 then counts[ShotConfig.EFFECTS[index].name] = count end
    left -= count
    leftChance -= chance
  end
  return counts
end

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
