--!strict
-- Regras do arremesso usadas pelo servidor e pelo cliente

local ShotConfig = {}

ShotConfig.COOLDOWN = 1 -- segundos entre arremessos
ShotConfig.GRAVITY = 15
ShotConfig.ARC_HEIGHT = 15 -- altura do arco acima da cesta

-- Retorna o tempo de subida e o tempo total de voo da bola
function ShotConfig.GetFlightTimes(startY: number, basketY: number): (number, number)
  local maxHeight = math.max(basketY + ShotConfig.ARC_HEIGHT, startY)
  local riseTime = math.sqrt((2 * (maxHeight - startY)) / ShotConfig.GRAVITY)
  local descentTime = math.sqrt((2 * (maxHeight - basketY)) / ShotConfig.GRAVITY)

  return riseTime, riseTime + descentTime
end

return ShotConfig
