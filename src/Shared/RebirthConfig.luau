--!strict
-- Regras do Rebirth usadas pelo servidor e pelo cliente

local RebirthConfig = {}

-- Shoot necessário (saldo atual) para cada Rebirth
RebirthConfig.SHOOT_PER_REBIRTH = 1000

-- Quantos Rebirths um saldo de Shoot rende. Para mudar a dificuldade, altere só aqui
function RebirthConfig.GetGain(shoot: number): number
  return math.floor(shoot / RebirthConfig.SHOOT_PER_REBIRTH)
end

return RebirthConfig
