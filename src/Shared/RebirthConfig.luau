--!strict
-- Regras do Rebirth usadas pelo servidor e pelo cliente

local RebirthConfig = {}

-- Shoot necessário (saldo atual) para cada Rebirth
RebirthConfig.SHOOT_PER_REBIRTH = 1000

-- Quantos Rebirths um saldo de Shoot rende; `multiplier` vem do upgrade RebirthMultiplier.
-- Para mudar a dificuldade, altere só aqui
function RebirthConfig.GetGain(shoot: number, multiplier: number?): number
  -- Rebirths são inteiros, mesmo com multiplicador quebrado (a folga cobre o ponto flutuante)
  return math.floor(math.floor(shoot / RebirthConfig.SHOOT_PER_REBIRTH) * (multiplier or 1) + 1e-6)
end

return RebirthConfig
