--!strict
-- Regras do arremesso usadas pelo servidor e pelo cliente

local ShotConfig = {}

ShotConfig.COOLDOWN = 1 -- segundos entre arremessos
ShotConfig.GRAVITY = 15
ShotConfig.ARC_HEIGHT = 15 -- altura do arco acima da cesta

-- Da mais rara para a mais comum. `chance` é a chance base por arremesso
ShotConfig.RARE_BASKETS = {
  { name = "Mitica", chance = 1 / 10000, multiplier = 500 },
  { name = "Lendaria", chance = 1 / 2500, multiplier = 50 },
  { name = "Epica", chance = 1 / 500, multiplier = 25 },
  { name = "Perfeita", chance = 1 / 20, multiplier = 3 },
}

-- Lendária garantida neste arremesso, uma única vez por jogador
ShotConfig.WELCOME_GIFT_SHOT = 20

-- Retorna o tempo de subida e o tempo total de voo da bola
function ShotConfig.GetFlightTimes(startY: number, basketY: number): (number, number)
  local maxHeight = math.max(basketY + ShotConfig.ARC_HEIGHT, startY)
  local riseTime = math.sqrt((2 * (maxHeight - startY)) / ShotConfig.GRAVITY)
  local descentTime = math.sqrt((2 * (maxHeight - basketY)) / ShotConfig.GRAVITY)

  return riseTime, riseTime + descentTime
end

return ShotConfig
