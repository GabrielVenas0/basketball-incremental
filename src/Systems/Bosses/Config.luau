--!strict
-- Chefes por nome. A pontuação do chefe entra com o duelo
export type Boss = {
  Duration: number, -- segundos de duelo
  UnlocksLayer: number, -- camada liberada na vitória (ver LayersConfig)
}

-- Estado enviado ao cliente
export type State = { Defeated: { [string]: boolean } }

local Public = {}

Public.Bosses = {
  Boss1 = { Duration = 60, UnlocksLayer = 2 },
} :: { [string]: Boss }

return Public
