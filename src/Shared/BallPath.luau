--!strict
-- Trajetória visual das bolas de um arremesso. Só aparência: o pagamento é do servidor.
-- Em vez de uma fila reta, as bolas saem em sequência, alternando os lados, cada uma com seu arco,
-- e convergem no aro. A primeira chega em `flightTime`, junto com o "+Shoot".
-- Sem tipos do Roblox e sem sorteio: o mesmo arremesso tem sempre o mesmo desenho

local BallPath = {}

local MAX_STAGGER = 0.09 -- segundos entre duas bolas
local MAX_SPREAD_TIME = 0.45 -- da primeira à última bola, para não invadir o próximo arremesso
-- Limites só do desenho (o pagamento conta todas as bolas), para a tela não ficar poluída
BallPath.MAX_VISIBLE_PER_SHOT = 4
BallPath.MAX_VISIBLE = 12
BallPath.EFFECT_EXTRA = 4 -- a mais, só para bolas com efeito

local GOLDEN = 0.618034 -- espalha os valores sem repetir o padrão entre bolas vizinhas

export type Ball = {
  delay: number, -- quando sai da mão
  startSide: number, -- afastamento lateral na saída, em diâmetros de bola
  bulge: number, -- abertura lateral no meio do voo, em studs
  extraArc: number, -- altura somada ao arco padrão, em studs
}

function BallPath.Plan(index: number, count: number): Ball
  if count <= 1 then
    return { delay = 0, startSide = 0, bulge = 0, extraArc = 0 }
  end

  local stagger = math.min(MAX_STAGGER, MAX_SPREAD_TIME / (count - 1))
  local side = if index % 2 == 1 then -1 else 1
  local spread = (index * GOLDEN) % 1

  return {
    delay = (index - 1) * stagger,
    startSide = side * (0.3 + 0.6 * spread),
    bulge = side * (0.5 + 2.5 * spread),
    extraArc = -1 + 3 * ((index * GOLDEN * GOLDEN) % 1),
  }
end

-- Altura da bola na fração `u` (0 a 1) do voo: parábola que sai de `startY`, tem o topo em `peakY`
-- e termina em `endY`
function BallPath.Height(u: number, startY: number, endY: number, peakY: number): number
  local rise = math.sqrt(math.max(peakY - startY, 0))
  local fall = math.sqrt(math.max(peakY - endY, 0))
  if rise + fall == 0 then return endY end

  local top = rise / (rise + fall)
  local scale = (rise + fall) * (rise + fall)
  return peakY - scale * (u - top) * (u - top)
end

-- Afastamento lateral em studs na fração `u` do voo; zero ao chegar no aro
function BallPath.Side(u: number, ball: Ball, ballSize: number): number
  return ball.startSide * ballSize * (1 - u) + ball.bulge * math.sin(math.pi * u)
end

return BallPath
